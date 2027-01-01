--[[--
MiauDoku for KOReader.

Place one cat in every row, column and coloured region; cats may not
touch, not even diagonally. Tap a cell: empty -> X -> cat -> empty.

Cat sprites are RGBA PNGs with a real transparent background. They are
loaded with RenderImage:loadImageFile (MuPDF renders them with
premultiplied alpha) and composited with BlitBuffer:pmulalphablitFrom,
which is the alpha-correct route for MuPDF images in KOReader
(plain blitFrom would paint the transparent area as an opaque box).
]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local CenterContainer = require("ui/widget/container/centercontainer")
local DataStorage = require("datastorage")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local LuaSettings = require("luasettings")
local RenderImage = require("ui/renderimage")
local Screen = Device.screen
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local _ = require("gettext")

local PLUGIN_DIR = (debug.getinfo(1, "S").source:match("^@?(.*/)") or "./")
local Logic = dofile(PLUGIN_DIR .. "logic.lua")
local PUZZLES = dofile(PLUGIN_DIR .. "puzzles.lua")

local COUNTS = {}
for size, list in pairs(PUZZLES) do COUNTS[size] = #list end

-- Pastel region colours (Kaleido) that also read as distinct greys,
-- each paired with a line pattern so regions stay distinguishable
-- on black & white e-ink.
local REGIONS = {
    { 120, 205, 175, "grid" },   -- mint
    { 170, 145, 225, "hstripes" }, -- lavender
    { 245, 170, 105, "diag" },   -- peach
    { 245, 150, 190, "vstripes" }, -- pink
    { 245, 215, 110, "diag2" },  -- butter
    { 125, 185, 240, "dots" },   -- sky
    { 145, 220, 140, "rings" },  -- leaf
    { 240, 170, 205, "cross" },  -- rose
    { 190, 195, 205, "hstripes2" }, -- grey-blue
    { 250, 195, 145, "vstripes2" }, -- apricot
    { 195, 170, 245, "dots2" },  -- lilac
}

-- Black & white mode: NOT a desaturation of the pastel palette. Each
-- region gets a clearly separated grey tone (near-white to dark grey)
-- PLUS its line pattern, so neighbouring regions differ by tone and by
-- pattern. Pattern ink flips to a lighter grey on the darkest tones.
local REGIONS_BW = {
    { 248, "grid" }, { 232, "hstripes" }, { 216, "diag" },
    { 200, "vstripes" }, { 184, "diag2" }, { 168, "dots" },
    { 152, "rings" }, { 136, "cross" }, { 120, "hstripes2" },
    { 104, "vstripes2" }, { 88, "dots2" },
}

local function color(r, g, b)
    if Blitbuffer.ColorRGB32 then
        return Blitbuffer.ColorRGB32(r, g, b, 0xFF)
    end
    return Blitbuffer.gray(math.floor((r + g + b) / 3 / 255 * 15 + 0.5))
end

-- paintRect aplana ColorRGB32 a gris (getColor8): en un panel Kaleido
-- las regiones pastel salían en escala de grises aunque el gato (imagen)
-- sí salía a color. paintRectRGB32 conserva el color; con colores
-- grises (r=g=b) se comporta igual, así que se usa siempre.
local function paint_rect(bb, x, y, w, h, col)
    if bb.paintRectRGB32 then
        bb:paintRectRGB32(x, y, w, h, col)
    else
        paint_rect(bb, x, y, w, h, col)
    end
end

local BLACK = color(30, 30, 30)
local WHITE = color(255, 255, 255)
local RED = color(200, 40, 40)
local GREEN = color(30, 150, 70)
local GRID = color(120, 110, 115)

-- Colour-screen detection: Device:hasColorScreen() is KOReader's
-- hardware capability flag (true on Kaleido/Android/SDL colour devices,
-- e.g. PocketBook Verse Pro Color PB634K3, false on plain grey e-ink).
-- Screen:isColorEnabled() instead reflects KOReader's colour-rendering
-- setting, which can be off on a colour panel (verified on a real
-- Verse Pro Color: Auto came up B/W). So Auto trusts the hardware flag
-- alone, and also accepts isColorEnabled as a positive signal; only
-- when neither says colour do we use the B/W palette. The in-game
-- selector (Automático / Color / Blanco y negro) overrides this.
local function device_has_color()
    local ok, has = pcall(function() return Device:hasColorScreen() end)
    if ok and has then return true end
    local ok2, enabled = pcall(function() return Screen:isColorEnabled() end)
    if ok2 and enabled then return true end
    return false
end

local function draw_thick_line(bb, x0, y0, x1, y1, thickness, col)
    local steps = math.max(math.abs(x1 - x0), math.abs(y1 - y0), 1)
    local half = math.floor(thickness / 2)
    for i = 0, steps do
        local x = math.floor(x0 + (x1 - x0) * i / steps)
        local y = math.floor(y0 + (y1 - y0) * i / steps)
        paint_rect(bb, x - half, y - half, thickness, thickness, col)
    end
end

local function draw_pattern(bb, kind, x, y, w, h, col, ox, oy)
    -- ox, oy: board-space origin so patterns continue across a region.
    local step = math.max(6, math.floor(w / 4))
    if kind == "grid" or kind == "cross" then
        for gx = x - ((x - ox) % step), x + w, step do
            if gx >= x and gx < x + w then paint_rect(bb, gx, y, 2, h, col) end
        end
        for gy = y - ((y - oy) % step), y + h, step do
            if gy >= y and gy < y + h then paint_rect(bb, x, gy, w, 2, col) end
        end
    elseif kind:sub(1, 8) == "hstripes" then
        for gy = y - ((y - oy) % step), y + h, step do
            if gy >= y and gy < y + h then paint_rect(bb, x, gy, w, 3, col) end
        end
    elseif kind:sub(1, 8) == "vstripes" then
        for gx = x - ((x - ox) % step), x + w, step do
            if gx >= x and gx < x + w then paint_rect(bb, gx, y, 3, h, col) end
        end
    elseif kind == "diag" or kind == "diag2" then
        local dir = kind == "diag" and 1 or -1
        for d = -h, w, step do
            local x0, y0 = x + d, dir == 1 and y or y + h
            local x1, y1 = x + d + dir * h, dir == 1 and y + h or y
            -- clip crudely by drawing only inside points
            local steps = h
            for i = 0, steps, 2 do
                local px = math.floor(x0 + (x1 - x0) * i / steps)
                local py = math.floor(y0 + (y1 - y0) * i / steps)
                if px >= x and px < x + w - 2 and py >= y and py < y + h - 2 then
                    paint_rect(bb, px, py, 3, 3, col)
                end
            end
        end
    elseif kind:sub(1, 4) == "dots" then
        for gy = y - ((y - oy) % step), y + h, step do
            for gx = x - ((x - ox) % step), x + w, step do
                if gx >= x and gx < x + w - 3 and gy >= y and gy < y + h - 3 then
                    paint_rect(bb, gx, gy, 4, 4, col)
                end
            end
        end
    elseif kind == "rings" then
        local cx, cy, r = x + w / 2, y + h / 2, w / 4
        for a = 0, 360, 8 do
            local px = math.floor(cx + r * math.cos(math.rad(a)))
            local py = math.floor(cy + r * math.sin(math.rad(a)))
            paint_rect(bb, px - 1, py - 1, 3, 3, col)
        end
    end
end

local img_cache = {}
local function img_bb(relpath, size)
    local key = relpath .. "@" .. size
    if img_cache[key] == nil then
        -- KOReader actual: renderImageFile(file, want_frames, w, h);
        -- MuPDF devuelve BB RGB32 con alfa premultiplicado.
        -- (loadImageFile ya no existe: llamarlo fallaba en silencio y
        -- los gatos caían al rectángulo blanco de reserva.)
        local ok, bb
        if RenderImage.renderImageFile then
            ok, bb = pcall(RenderImage.renderImageFile, RenderImage,
                PLUGIN_DIR .. relpath, false, size, size)
        elseif RenderImage.loadImageFile then
            -- Versiones viejas: el 2º argumento es "alpha" y debe ser true.
            ok, bb = pcall(RenderImage.loadImageFile, RenderImage,
                PLUGIN_DIR .. relpath, true, size, size)
        end
        img_cache[key] = (ok and bb) or false
    end
    return img_cache[key] or nil
end
local function cat_bb(index, size)
    return img_bb("cats/cat" .. index .. ".png", size)
end
local function blit_img(bb, relpath, x, y, size)
    local img = img_bb(relpath, size)
    if not img then return false end
    local iw = img.getWidth and img:getWidth() or size
    local ih = img.getHeight and img:getHeight() or size
    local w, h = math.min(iw, size), math.min(ih, size)
    local dx, dy = x + math.floor((size - w) / 2), y + math.floor((size - h) / 2)
    local done = false
    if Screen.sw_dithering and bb.ditherpmulalphablitFrom then
        done = pcall(bb.ditherpmulalphablitFrom, bb, img, dx, dy, 0, 0, w, h)
    end
    if not done then
        bb:pmulalphablitFrom(img, dx, dy, 0, 0, w, h)
    end
    return true
end

-- Widget de imagen cuadrada con alfa (medallas, ilustración victoria).
local ImgWidget = InputContainer:extend{ path = "", size = 100 }
function ImgWidget:init()
    self.dimen = Geom:new{ w = self.size, h = self.size }
end
function ImgWidget:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    blit_img(bb, self.path, x, y, self.size)
end


-- Rounded pill buttons -----------------------------------------------------
-- KOReader has no native rounded buttons, so pills are drawn by hand with
-- BlitBuffer: a rounded-rectangle fill (centre + side rects + corner
-- circles, scanline by scanline) with a soft plum border, kawaii
-- stationery style. Active pills (current level, toggle on) get a pink
-- fill that also reads as a distinct mid-grey on B/W e-ink; text stays
-- dark for contrast either way.

local PILL_BORDER = color(150, 110, 125)
local PILL_FILL = color(255, 252, 253)
local PILL_ACTIVE = color(246, 184, 205)
local PILL_TEXT = color(90, 50, 65)

local function fill_rounded_rect(bb, x, y, w, h, radius, col)
    radius = math.min(radius, math.floor(h / 2), math.floor(w / 2))
    paint_rect(bb, x + radius, y, w - 2 * radius, h, col)
    paint_rect(bb, x, y + radius, radius, h - 2 * radius, col)
    paint_rect(bb, x + w - radius, y + radius, radius, h - 2 * radius, col)
    for dy = 0, radius - 1 do
        local dx = math.floor(math.sqrt(radius * radius
            - (radius - dy - 0.5) * (radius - dy - 0.5)))
        paint_rect(bb, x + radius - dx, y + dy, dx, 1, col)
        paint_rect(bb, x + w - radius, y + dy, dx, 1, col)
        paint_rect(bb, x + radius - dx, y + h - 1 - dy, dx, 1, col)
        paint_rect(bb, x + w - radius, y + h - 1 - dy, dx, 1, col)
    end
end

local PillButton = InputContainer:extend{
    text = "",
    width = 100,
    height = 44,
    active = false,
    bw = false,
    font_size = 20,
    callback = nil,
}

function PillButton:init()
    self.dimen = Geom:new{ w = self.width, h = self.height }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
    }
    self.label = TextWidget:new{
        text = self.text,
        face = Font:getFace("cfont", self.font_size),
        fgcolor = (self.bw and self.active) and WHITE
            or (self.bw and BLACK or PILL_TEXT),
    }
end

function PillButton:onTap()
    if self.callback then self.callback() end
    return true
end

function PillButton:paintTo(bb, x, y)
    -- Sin esto el GestureRange queda en (0,0) y el botón no responde.
    self.dimen.x, self.dimen.y = x, y
    local radius = math.floor(self.height / 2)
    local border = math.max(2, Screen:scaleBySize(2))
    -- B/W: white pill, black border; active = dark grey, white text.
    local border_col = self.bw and BLACK or PILL_BORDER
    local fill_col = self.bw
        and (self.active and color(45, 45, 45) or WHITE)
        or (self.active and PILL_ACTIVE or PILL_FILL)
    fill_rounded_rect(bb, x, y, self.width, self.height, radius, border_col)
    fill_rounded_rect(bb, x + border, y + border,
        self.width - 2 * border, self.height - 2 * border,
        radius - border, fill_col)
    local size = self.label:getSize()
    self.label:paintTo(bb,
        x + math.floor((self.width - size.w) / 2),
        y + math.floor((self.height - size.h) / 2))
end

-- One row of pills spanning the given width, equal widths, small gaps.
local function pill_height()
    return Screen:scaleBySize(46)
end

local function pill_row(width, buttons, font_size, bw)
    local gap = Screen:scaleBySize(8)
    local margin = Screen:scaleBySize(10)
    local height = pill_height()
    local usable = width - 2 * margin - gap * (#buttons - 1)
    local btn_w = math.floor(usable / #buttons)
    local row = HorizontalGroup:new{ align = "center" }
    row[#row + 1] = HorizontalSpan:new{ width = margin }
    for i, b in ipairs(buttons) do
        if i > 1 then row[#row + 1] = HorizontalSpan:new{ width = gap } end
        row[#row + 1] = PillButton:new{
            text = b.text,
            width = btn_w,
            height = height,
            active = b.active or false,
            bw = bw or false,
            font_size = font_size or 20,
            callback = b.callback,
        }
    end
    return row
end

-- Board widget ------------------------------------------------------------

local Board = InputContainer:extend{
    game = nil,
    bw = false,
    show_correct = false,
    wrong_mark = nil, -- {r=, c=} flagged by ¿Mal puesto?
    on_tap = nil,
}

function Board:init()
    local side = self.board_px
        or math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.92)
    self.board_px = side
    self.cell = math.floor(self.board_px / self.game.size)
    self.board_px = self.cell * self.game.size
    self.dimen = Geom:new{ w = self.board_px, h = self.board_px }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
    }
end

function Board:onTap(_, ges)
    -- ges.pos es absoluto en pantalla; restar el origen del tablero
    -- (título + fila de niveles) o la marca cae filas más abajo.
    local c = math.floor((ges.pos.x - (self.dimen.x or 0)) / self.cell) + 1
    local r = math.floor((ges.pos.y - (self.dimen.y or 0)) / self.cell) + 1
    if r >= 1 and r <= self.game.size and c >= 1 and c <= self.game.size and self.on_tap then
        self.on_tap(r, c)
    end
    return true
end

function Board:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local game, cell = self.game, self.cell
    local conflicts = Logic.conflicts(game)
    for r = 1, game.size do
        for c = 1, game.size do
            local cx, cy = x + (c - 1) * cell, y + (r - 1) * cell
            local region_idx = Logic.region_at(game, r, c) + 1
            local tone -- region lightness 0-255, for contrast choices
            if self.bw then
                local reg = REGIONS_BW[region_idx]
                tone = reg[1]
                paint_rect(bb, cx, cy, cell, cell, color(tone, tone, tone))
                local ink = tone > 150 and tone - 52 or tone + 62
                draw_pattern(bb, reg[2], cx, cy, cell, cell,
                    color(ink, ink, ink), x, y)
            else
                local region = REGIONS[region_idx]
                tone = math.floor((region[1] + region[2] + region[3]) / 3)
                paint_rect(bb, cx, cy, cell, cell, color(region[1], region[2], region[3]))
                local dark = color(math.floor(region[1] * 0.72),
                    math.floor(region[2] * 0.72), math.floor(region[3] * 0.72))
                draw_pattern(bb, region[4], cx, cy, cell, cell, dark, x, y)
            end
            local grid_col = self.bw and BLACK or GRID
            paint_rect(bb, cx, cy, cell, 1, grid_col)
            paint_rect(bb, cx, cy, 1, cell, grid_col)

            local v = game.cells[(r - 1) * game.size + c]
            if v == Logic.X_MANUAL or v == Logic.X_AUTO then
                local m = math.floor(cell * 0.28)
                local thick = math.max(3, math.floor(cell * 0.09))
                -- Very dark X; white on the darkest B/W greys so it
                -- never disappears into the region tone.
                local col
                if self.bw and tone <= 120 then
                    col = v == Logic.X_MANUAL and WHITE or color(205, 205, 205)
                else
                    col = v == Logic.X_MANUAL and BLACK or color(90, 90, 90)
                end
                draw_thick_line(bb, cx + m, cy + m, cx + cell - m, cy + cell - m, thick, col)
                draw_thick_line(bb, cx + cell - m, cy + m, cx + m, cy + cell - m, thick, col)
            elseif v == Logic.CAT then
                local idx = ((r * 7 + c * 3) % 9)
                -- B/N: sprite en escala de grises, sin halo ni caja
                -- blanca; la transparencia deja ver la región.
                local cat_path = (self.bw and "cats-bw/cat" or "cats/cat")
                    .. idx .. ".png"
                if blit_img(bb, cat_path, cx, cy, cell) then
                    -- Alfa premultiplicado: lo transparente deja ver la región.
                else
                    paint_rect(bb, cx + cell * 0.2, cy + cell * 0.25,
                        cell * 0.6, cell * 0.55, WHITE)
                    paint_rect(bb, cx + cell * 0.2, cy + cell * 0.25,
                        cell * 0.6, 2, BLACK)
                end
                if conflicts[r .. "," .. c] then
                    local t = math.max(2, math.floor(cell * 0.06))
                    local frame = self.bw and BLACK or RED
                    paint_rect(bb, cx + 1, cy + 1, cell - 2, t, frame)
                    paint_rect(bb, cx + 1, cy + cell - 1 - t, cell - 2, t, frame)
                    paint_rect(bb, cx + 1, cy + 1, t, cell - 2, frame)
                    paint_rect(bb, cx + cell - 1 - t, cy + 1, t, cell - 2, frame)
                end
                -- Corner marks: small, high-contrast, visible on e-ink.
                local badge = math.max(14, math.floor(cell * 0.34))
                local bx, by = cx + cell - badge - 2, cy + 2
                local function badge_bg(dark)
                    -- B/W: wrong = black X on white, correct = white
                    -- check on black, so they differ by shape AND tone.
                    local bg = dark and BLACK or WHITE
                    local edge = dark and WHITE or BLACK
                    paint_rect(bb, bx, by, badge, badge, bg)
                    paint_rect(bb, bx, by, badge, 2, edge)
                    paint_rect(bb, bx, by + badge - 2, badge, 2, edge)
                    paint_rect(bb, bx, by, 2, badge, edge)
                    paint_rect(bb, bx + badge - 2, by, 2, badge, edge)
                end
                if self.wrong_mark and self.wrong_mark.r == r and self.wrong_mark.c == c then
                    badge_bg(false)
                    local m = math.floor(badge * 0.24)
                    local t = math.max(3, math.floor(badge * 0.16))
                    local xcol = self.bw and BLACK or RED
                    draw_thick_line(bb, bx + m, by + m, bx + badge - m, by + badge - m, t, xcol)
                    draw_thick_line(bb, bx + badge - m, by + m, bx + m, by + badge - m, t, xcol)
                elseif self.show_correct and Logic.is_correct_cat(game, r, c) then
                    badge_bg(self.bw)
                    local t = math.max(3, math.floor(badge * 0.16))
                    local ccol = self.bw and WHITE or GREEN
                    draw_thick_line(bb, bx + badge * 0.18, by + badge * 0.55,
                        bx + badge * 0.42, by + badge * 0.8, t, ccol)
                    draw_thick_line(bb, bx + badge * 0.42, by + badge * 0.8,
                        bx + badge * 0.85, by + badge * 0.22, t, ccol)
                end
            end
        end
    end
    local grid_col = self.bw and BLACK or GRID
    paint_rect(bb, x, y + self.board_px - 1, self.board_px, 1, grid_col)
    paint_rect(bb, x + self.board_px - 1, y, 1, self.board_px, grid_col)
end

-- Plugin ------------------------------------------------------------------

local MiauDoku = WidgetContainer:extend{
    name = "miaudoku",
    is_doc_only = false,
}

function MiauDoku:init()
    -- Settings file renamed with the game (Meowdoku -> MiauDoku);
    -- migrate the old file once so saved games/stats survive.
    local settings_dir = DataStorage:getSettingsDir()
    local new_path = settings_dir .. "/miaudoku.lua"
    local old_path = settings_dir .. "/meowdoku.lua"
    local probe = io.open(new_path, "r")
    if probe then
        probe:close()
    else
        local old = io.open(old_path, "r")
        if old then
            local data = old:read("*a")
            old:close()
            local new = io.open(new_path, "w")
            if new then new:write(data) new:close() end
        end
    end
    self.settings = LuaSettings:open(new_path)
    self.stats = self.settings:readSetting("stats") or {
        solved = {}, best = {}, total_time = {}, count = {},
        no_hint = 0, medals = {}, daily = { streak = 0, best = 0 },
    }
    self.options = self.settings:readSetting("options") or {
        auto_x = true, show_correct = false,
    }
    -- "auto" (detect screen), "color" or "bw"; saved in settings.
    self.options.display_mode = self.options.display_mode or "auto"
    self.stats.played = self.stats.played or {}
    self.stats.medals = Logic.migrate_medals(self.stats.medals)
    self.ui.menu:registerToMainMenu(self)
end

function MiauDoku:addToMainMenu(menu_items)
    menu_items.miaudoku = {
        text = _("MiauDoku"),
        sorting_hint = "tools",
        callback = function() self:showGame() end,
    }
end

function MiauDoku:save()
    self.settings:saveSetting("stats", self.stats)
    self.settings:saveSetting("options", self.options)
    if self.game then
        local cells = {}
        for i = 1, #self.game.cells do cells[i] = tostring(self.game.cells[i]) end
        self.settings:saveSetting("current", {
            size = self.size, index = self.index, daily = self.is_daily,
            cells = table.concat(cells), seconds = self.game.seconds,
            had_wrong = self.game.had_wrong,
            hints = self.game.hints,
        })
    end
    self.settings:flush()
end

function MiauDoku:loadPuzzle(size, index, is_daily)
    self.size, self.index, self.is_daily = size, index, is_daily or false
    self.game = Logic.new_game(size, PUZZLES[size][index])
    self.wrong_mark = nil
    local saved = self.settings:readSetting("current")
    if saved and saved.size == size and saved.index == index
        and saved.cells and #saved.cells == size * size then
        for i = 1, #saved.cells do
            self.game.cells[i] = tonumber(saved.cells:sub(i, i)) or 0
        end
        self.game.seconds = saved.seconds or 0
        self.game.hints = saved.hints or 0
        self.game.had_wrong = saved.had_wrong or false
        self.game.solved = Logic.is_solved(self.game)
    end
end

function MiauDoku:statusText()
    local solved_n = 0
    local set = self.stats.solved[self.size] or {}
    for _ in pairs(set) do solved_n = solved_n + 1 end
    return string.format("Puzzle %d/%d   Gatitos %d/%d   %s   Resueltos %d/%d%s",
        self.index, COUNTS[self.size], Logic.cat_count(self.game), self.size,
        Logic.format_time(self.game.seconds), solved_n, COUNTS[self.size],
        self.is_daily and ("   Racha " .. (self.stats.daily.streak or 0)) or "")
end

function MiauDoku:refresh()
    if self.dialog then UIManager:setDirty(self.dialog, "ui") end
end

function MiauDoku:tick()
    self.tick_scheduled = false
    if not self.dialog then return end
    if not self.game.solved then
        self.game.seconds = self.game.seconds + 1
        -- Solo se redibuja la línea de estado, con refresco "ui"
        -- (parcial sin parpadeo) y limitado a su región. Nunca la
        -- pantalla entera: en e-ink eso parpadea cada segundo.
        if self.status_widget and not self.page then
            self.status_widget:setText(self:statusText())
            local region = self.status_widget.dimen
            if region and region.w and region.w > 0 then
                UIManager:setDirty(self.dialog, "ui", region)
            end
        end
    end
    self:scheduleTick()
end

-- Un solo temporizador: showGame/rebuild se llaman en cada toque y
-- antes cada llamada lanzaba otra cadena de ticks en paralelo.
function MiauDoku:scheduleTick()
    if self.tick_scheduled then return end
    self.tick_scheduled = true
    UIManager:scheduleIn(1, function() self:tick() end)
end

function MiauDoku:pageDialog(title, build_widgets)
    -- Ventana flotante modal: fondo atenuado que tapa el juego y
    -- tarjeta blanca centrada con bordes redondeados (como victoria).
    -- Antes era una página a pantalla completa más corta que la
    -- pantalla y los botones de abajo asomaban inutilizables.
    local width, height = Screen:getWidth(), Screen:getHeight()
    local card_w = math.floor(width * 0.94)
    local pad = Screen:scaleBySize(16)
    local inner_w = card_w - 2 * pad
    local content = VerticalGroup:new{ align = "center" }
    content[#content + 1] = TitleBar:new{
        title = title,
        width = inner_w,
        close_callback = function()
            UIManager:close(self.page, "ui")
            self.page = nil
            self:rebuild()
        end,
    }
    for _, w in ipairs(build_widgets(inner_w)) do
        content[#content + 1] = w
    end
    local card = FrameContainer:new{
        background = WHITE,
        bordersize = Screen:scaleBySize(2),
        color = color(150, 110, 125),
        radius = Screen:scaleBySize(24),
        padding = pad,
        content,
    }
    self.page = InputContainer:new{
        dimen = Geom:new{ w = width, h = height },
        modal = true,
        covers_fullscreen = true,
        FrameContainer:new{
            background = color(205, 200, 205),
            bordersize = 0, padding = 0,
            CenterContainer:new{
                dimen = Geom:new{ w = width, h = height },
                card,
            },
        },
    }
    UIManager:show(self.page, "ui")
end

local function text_line(text, size, bold)
    return TextWidget:new{
        text = text,
        face = Font:getFace(bold and "tfont" or "cfont", size or 20),
    }
end

function MiauDoku:onSolved()
    if self.is_daily then
        local _, _, today = Logic.daily_puzzle(os.date("*t"), COUNTS)
        Logic.update_streak(self.stats.daily, today)
    end
    local earned = Logic.record_solve(self.stats, self.size, self.index,
        self.game.seconds, self.game.hints, COUNTS,
        { hour = os.date("*t").hour, had_wrong = self.game.had_wrong })
    self:save()
    local width = Screen:getWidth()
    local img_size = math.floor(math.min(width, Screen:getHeight()) * 0.42)
    local widgets = {
        ImgWidget:new{ path = "victoria.png", size = img_size },
        text_line("¡Puzzle resuelto!", 30, true),
        VerticalSpan:new{ width = Screen:scaleBySize(6) },
        text_line("Tiempo: " .. Logic.format_time(self.game.seconds)
            .. "    Pistas: " .. self.game.hints, 22),
        text_line("Mejor tiempo en este nivel: "
            .. Logic.format_time(self.stats.best[self.size]), 22),
    }
    if self.is_daily then
        widgets[#widgets + 1] = text_line(
            "Puzzle del día · Racha: " .. (self.stats.daily.streak or 0), 22)
    end
    if #earned > 0 then
        widgets[#widgets + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }
        widgets[#widgets + 1] = text_line("¡Medallas nuevas!", 24, true)
        local row = HorizontalGroup:new{ align = "center" }
        local msize = math.min(Screen:scaleBySize(90),
            math.floor(width / math.max(#earned, 1)) - 10)
        for _, id in ipairs(earned) do
            local medal = Logic.MEDAL_BY_ID[id]
            if medal then
                row[#row + 1] = ImgWidget:new{
                    path = "medals/" .. medal.img .. ".png", size = msize }
            end
        end
        widgets[#widgets + 1] = row
        for _, id in ipairs(earned) do
            local medal = Logic.MEDAL_BY_ID[id]
            if medal then
                widgets[#widgets + 1] = text_line(
                    medal.name .. " — " .. medal.desc, 19)
            end
        end
    end
    widgets[#widgets + 1] = VerticalSpan:new{ width = Screen:scaleBySize(14) }
    widgets[#widgets + 1] = pill_row(math.floor(width * 0.94) - Screen:scaleBySize(32), {
        { text = "Siguiente", active = true, callback = function()
            UIManager:close(self.page, "ui"); self.page = nil
            self.settings:saveSetting("current", nil)
            self:loadPuzzle(self.size, self:randomUnsolved(self.size), false)
            self:save(); self:rebuild()
        end },
        { text = "Cerrar", callback = function()
            UIManager:close(self.page, "ui"); self.page = nil
            self:rebuild()
        end },
    }, 20, self.bw)
    self:pageDialog("MiauDoku", function() return widgets end)
end

-- Barras de progreso por nivel para Estadísticas.
local BarsWidget = InputContainer:extend{ rows = {}, width = 600 }
function BarsWidget:init()
    self.row_h = Screen:scaleBySize(52)
    self.dimen = Geom:new{ w = self.width, h = self.row_h * #self.rows }
    self.labels = {}
    for i, row in ipairs(self.rows) do
        self.labels[i] = TextWidget:new{
            text = row.label, face = Font:getFace("cfont", 19) }
    end
end
function BarsWidget:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    for i, row in ipairs(self.rows) do
        local ry = y + (i - 1) * self.row_h
        self.labels[i]:paintTo(bb, x + Screen:scaleBySize(14), ry)
        local bar_y = ry + Screen:scaleBySize(30)
        local bar_w = self.width - Screen:scaleBySize(28)
        local bar_h = Screen:scaleBySize(12)
        fill_rounded_rect(bb, x + Screen:scaleBySize(14), bar_y, bar_w, bar_h,
            math.floor(bar_h / 2), color(225, 218, 228))
        local fill_w = math.floor(bar_w * row.frac)
        if fill_w > bar_h then
            fill_rounded_rect(bb, x + Screen:scaleBySize(14), bar_y,
                fill_w, bar_h, math.floor(bar_h / 2), color(224, 112, 140))
        end
    end
end

function MiauDoku:showStats()
    local total, done = 0, 0
    for size, count in pairs(COUNTS) do
        total = total + count
        local set = self.stats.solved[size] or {}
        for _ in pairs(set) do done = done + 1 end
    end
    local medals_n = 0
    for _ in pairs(self.stats.medals) do medals_n = medals_n + 1 end
    local width = Screen:getWidth()
    local rows = {}
    for _, level in ipairs(Logic.LEVELS) do
        local size = level.size
        local set = self.stats.solved[size] or {}
        local n = 0
        for _ in pairs(set) do n = n + 1 end
        local avg = self.stats.count[size]
            and math.floor(self.stats.total_time[size] / self.stats.count[size]) or nil
        rows[#rows + 1] = {
            frac = COUNTS[size] > 0 and n / COUNTS[size] or 0,
            label = string.format("%s %d: %d/%d (%d%%)  Mejor %s · Media %s",
                level.name, size, n, COUNTS[size],
                math.floor(n / COUNTS[size] * 100 + 0.5),
                Logic.format_time(self.stats.best[size]),
                Logic.format_time(avg)),
        }
    end
    local img_size = math.floor(math.min(width, Screen:getHeight()) * 0.24)
    self:pageDialog("Estadísticas", function(inner_w) return {
        ImgWidget:new{ path = "victoria.png", size = img_size },
        text_line(string.format("Completado: %d/%d (%d%%)",
            done, total, math.floor(done / total * 100 + 0.5)), 24, true),
        text_line(string.format("Racha del día: %d (récord %d)   Medallas: %d/25",
            self.stats.daily.streak or 0, self.stats.daily.best or 0,
            medals_n), 20),
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
        BarsWidget:new{ rows = rows, width = inner_w },
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
        pill_row(inner_w, {
            { text = "Ver medallas", active = true, callback = function()
                UIManager:close(self.page, "ui"); self.page = nil
                self:showMedals()
            end },
            { text = "Volver", callback = function()
                UIManager:close(self.page, "ui"); self.page = nil
                self:rebuild()
            end },
        }, 20, self.bw),
    } end)
end

-- Rejilla de medallas 5×5. Bloqueadas: solo la gris con "?", sin
-- nombre ni descripción (secreto). Al tocar, texto explicativo abajo.
local MedalGrid = InputContainer:extend{
    medals = {}, unlocked = {}, selected = nil, on_select = nil, width = 600,
}
function MedalGrid:init()
    self.cols = 5
    self.cell = math.floor(self.width / self.cols)
    self.rows = math.ceil(#self.medals / self.cols)
    self.dimen = Geom:new{ w = self.cell * self.cols, h = self.cell * self.rows }
    self.ges_events = {
        Tap = { GestureRange:new{ ges = "tap", range = self.dimen } },
    }
end
function MedalGrid:onTap(_, ges)
    local c = math.floor((ges.pos.x - (self.dimen.x or 0)) / self.cell) + 1
    local r = math.floor((ges.pos.y - (self.dimen.y or 0)) / self.cell) + 1
    local idx = (r - 1) * self.cols + c
    if self.medals[idx] and self.on_select then self.on_select(idx) end
    return true
end
function MedalGrid:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local pad = math.floor(self.cell * 0.06)
    for i, medal in ipairs(self.medals) do
        local cx = x + ((i - 1) % self.cols) * self.cell
        local cy = y + math.floor((i - 1) / self.cols) * self.cell
        if i == self.selected then
            -- Anillo redondo fino siguiendo la forma de la medalla;
            -- sin cuadrado de color detrás (pedido de Valentina).
            local r = math.floor(self.cell / 2) - 3
            local ccx, ccy = cx + self.cell / 2, cy + self.cell / 2
            local ring = color(190, 90, 125)
            for dy = -r, r do
                local dx = math.sqrt(math.max(0, r * r - dy * dy))
                local inner = math.sqrt(math.max(0, (r - 4) * (r - 4) - dy * dy))
                local w = math.max(1, math.floor(dx - inner))
                paint_rect(bb, math.floor(ccx - dx), math.floor(ccy + dy), w, 1, ring)
                paint_rect(bb, math.floor(ccx + dx) - w, math.floor(ccy + dy), w, 1, ring)
            end
        end
        local path = self.unlocked[medal.id]
            and ("medals/" .. medal.img .. ".png") or "medals/bloqueada.png"
        blit_img(bb, path, cx + pad, cy + pad, self.cell - 2 * pad)
    end
end

function MiauDoku:showMedals(selected)
    local width = Screen:getWidth()
    local medals_n = 0
    for _ in pairs(self.stats.medals) do medals_n = medals_n + 1 end
    local info_title, info_desc
    if selected and Logic.MEDALS[selected] then
        local medal = Logic.MEDALS[selected]
        if self.stats.medals[medal.id] then
            info_title = medal.name
            info_desc = medal.desc
        else
            info_title = "Logro secreto"
            info_desc = "Sigue jugando para descubrirlo…"
        end
    else
        info_title = "Toca una medalla"
        info_desc = "Las de colores ya son tuyas; las grises son secretas."
    end
    self:pageDialog("Tus medallas", function(inner_w) return {
        text_line("Medallas: " .. medals_n .. " / 25", 24, true),
        VerticalSpan:new{ width = Screen:scaleBySize(6) },
        MedalGrid:new{
            medals = Logic.MEDALS, unlocked = self.stats.medals,
            selected = selected,
            width = math.min(inner_w, math.floor(Screen:getHeight() * 0.55)),
            on_select = function(idx)
                UIManager:close(self.page, "ui"); self.page = nil
                self:showMedals(idx)
            end,
        },
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
        text_line(info_title, 24, true),
        text_line(info_desc, 20),
        VerticalSpan:new{ width = Screen:scaleBySize(12) },
        pill_row(inner_w, {
            { text = "Volver al juego", active = true, callback = function()
                UIManager:close(self.page, "ui"); self.page = nil
                self:rebuild()
            end },
        }, 20, self.bw),
    } end)
end

function MiauDoku:showPicker()
    local set = self.stats.solved[self.size] or {}
    local buttons, row = {}, {}
    for i = 1, COUNTS[self.size] do
        local index = i
        row[#row + 1] = {
            text = (set[i] and "✓" or "") .. i,
            callback = function()
                UIManager:close(self.picker, "ui")
                self:loadPuzzle(self.size, index, false)
                self:rebuild()
            end,
        }
        if #row == 8 or i == COUNTS[self.size] then
            buttons[#buttons + 1] = row
            row = {}
        end
    end
    self.picker = ButtonDialog:new{
        title = "Elige un puzzle (" .. self.size .. "×" .. self.size .. ")",
        buttons = buttons,
    }
    UIManager:show(self.picker, "ui")
end

-- Puzzle al azar que aún no esté completado; si ya están todos, cualquiera.
function MiauDoku:randomUnsolved(size)
    local set = (self.stats and self.stats.solved[size]) or {}
    local pending = {}
    for i = 1, COUNTS[size] do
        if not set[i] then pending[#pending + 1] = i end
    end
    if #pending == 0 then return math.random(COUNTS[size]) end
    return pending[math.random(#pending)]
end

function MiauDoku:rebuild()
    -- Actualización en el sitio: cerrar y reabrir el dialog forzaba
    -- un refresco completo con parpadeo en cada toque. Se sustituye
    -- el contenido y se marca sucio con "ui" (parcial, sin flash).
    self:showGame(true)
end

-- Toque en casilla: solo se repinta el tablero y la línea de estado.
function MiauDoku:refreshBoard()
    if not self.dialog or not self.board then return self:rebuild() end
    self.board.game = self.game
    self.board.wrong_mark = self.wrong_mark
    self.board.show_correct = self.options.show_correct
    if self.status_widget then
        self.status_widget:setText(self:statusText())
    end
    local region = self.board.dimen
    if region and region.w and region.w > 0 then
        UIManager:setDirty(self.dialog, "ui", region)
        if self.status_widget and self.status_widget.dimen then
            UIManager:setDirty(self.dialog, "ui", self.status_widget.dimen)
        end
    else
        UIManager:setDirty(self.dialog, "ui")
    end
end

function MiauDoku:showGame(keep)
    if not keep or not self.game then
        local saved = self.settings:readSetting("current")
        if saved and PUZZLES[saved.size] and PUZZLES[saved.size][saved.index] then
            self:loadPuzzle(saved.size, saved.index, saved.daily)
        else
            self:loadPuzzle(6, 1, false)
        end
    end

    local width = Screen:getWidth()
    local height = Screen:getHeight()
    local bw = self.options.display_mode == "bw"
        or (self.options.display_mode == "auto" and not device_has_color())
    self.bw = bw
    -- Tablero dimensionado por el alto que queda tras título, fila de
    -- niveles, estado y 4 filas de botones (antes 92% del ancho y lo
    -- de abajo quedaba fuera de pantalla en 1072x1448).
    local title_probe = TitleBar:new{ title = "MiauDoku", width = width }
    local title_h = title_probe:getSize().h
    local status_probe = TextWidget:new{
        text = "x", face = Font:getFace("smallinfofont") }
    local status_h = status_probe:getSize().h
    local spans_h = Screen:scaleBySize(6 + 6 + 8 + 8 + 8)
    local avail_h = height - title_h - status_h - spans_h
        - 5 * pill_height() - Screen:scaleBySize(12)
    local board_px = math.max(Screen:scaleBySize(200),
        math.min(width - Screen:scaleBySize(16), avail_h))
    local board = Board:new{
        board_px = board_px,
        game = self.game,
        bw = bw,
        show_correct = self.options.show_correct,
        wrong_mark = self.wrong_mark,
        on_tap = function(r, c)
            if self.game.solved then return end
            self.wrong_mark = nil
            self.stats.played[self.size] = true
            Logic.tap(self.game, r, c, self.options.auto_x)
            self:save()
            self:refreshBoard()
            if self.game.solved then self:onSolved() end
        end,
    }
    self.board = board

    local level_buttons = {}
    for _, level in ipairs(Logic.LEVELS) do
        local size = level.size
        level_buttons[#level_buttons + 1] = {
            text = (size == self.size and "● " or "") .. level.name .. " " .. size,
            active = size == self.size,
            callback = function()
                self.settings:saveSetting("current", nil)
                self:loadPuzzle(size, self:randomUnsolved(size), false)
                self:save()
                self:rebuild()
            end,
        }
    end

    local function btn(text, callback, active)
        return { text = text, callback = callback, active = active }
    end

    self.status_widget = TextWidget:new{
        text = self:statusText(),
        face = Font:getFace("smallinfofont"),
    }

    local content = VerticalGroup:new{
        align = "center",
        TitleBar:new{
            title = "MiauDoku",
            width = width,
            close_callback = function()
                self:save()
                UIManager:close(self.dialog, "ui")
                self.dialog = nil
                self.frame = nil
            end,
        },
        pill_row(width, level_buttons, 17, bw),
        CenterContainer:new{
            dimen = Geom:new{ w = width, h = board.board_px },
            board,
        },
        VerticalSpan:new{ width = Screen:scaleBySize(6) },
        self.status_widget,
        VerticalSpan:new{ width = Screen:scaleBySize(6) },
        pill_row(width, {
                btn("Pista", function()
                    if Logic.hint(self.game, self.options.auto_x) then
                        self:save(); self:rebuild()
                        if self.game.solved then self:onSolved() end
                    end
                end),
                btn("Reiniciar", function()
                    self.settings:saveSetting("current", nil)
                    self:loadPuzzle(self.size, self.index, self.is_daily)
                    self:save(); self:rebuild()
                end),
                btn("Nuevo", function()
                    self.settings:saveSetting("current", nil)
                    self:loadPuzzle(self.size, self:randomUnsolved(self.size), false)
                    self:save(); self:rebuild()
                end),
                btn("¿Mal puesto?", function()
                    local r, c = Logic.first_wrong_cat(self.game)
                    if r then
                        self.wrong_mark = { r = r, c = c }
                        self:rebuild()
                    else
                        UIManager:show(InfoMessage:new{
                            text = "Ningún gatito está mal puesto. 🐾",
                        }, "ui")
                    end
                end),
        }, nil, bw),
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
        pill_row(width, {
                btn("Del día", function()
                    local size, index = Logic.daily_puzzle(os.date("*t"), COUNTS)
                    self.settings:saveSetting("current", nil)
                    self:loadPuzzle(size, index, true)
                    self:save(); self:rebuild()
                end),
                btn("Puzzles", function() self:showPicker() end),
                btn("Datos", function() self:showStats() end),
                btn("Medallas", function() self:showMedals() end),
        }, nil, bw),
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
        pill_row(width, {
                btn("Ver aciertos: " .. (self.options.show_correct and "Sí" or "No"),
                    function()
                        self.options.show_correct = not self.options.show_correct
                        self:save(); self:rebuild()
                    end, self.options.show_correct),
                btn("× automáticas: " .. (self.options.auto_x and "Sí" or "No"),
                    function()
                        self.options.auto_x = not self.options.auto_x
                        Logic.refresh_auto_x(self.game, self.options.auto_x)
                        self:save(); self:rebuild()
                    end, self.options.auto_x),
        }, nil, bw),
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
        pill_row(width, {
                btn("Pantalla: Auto", function()
                    self.options.display_mode = "auto"
                    self:save(); self:rebuild()
                end, self.options.display_mode == "auto"),
                btn("Color", function()
                    self.options.display_mode = "color"
                    self:save(); self:rebuild()
                end, self.options.display_mode == "color"),
                btn("Blanco y negro", function()
                    self.options.display_mode = "bw"
                    self:save(); self:rebuild()
                end, self.options.display_mode == "bw"),
        }, nil, bw),
    }

    if self.dialog and self.frame then
        self.frame[1] = content
        UIManager:setDirty(self.dialog, "ui")
    else
        self.frame = FrameContainer:new{
            background = WHITE,
            bordersize = 0,
            padding = 0,
            content,
        }
        self.dialog = InputContainer:new{
            dimen = Geom:new{ w = width, h = Screen:getHeight() },
            covers_fullscreen = true,
            self.frame,
        }
        UIManager:show(self.dialog, "ui")
    end
    self:scheduleTick()
end

return MiauDoku
