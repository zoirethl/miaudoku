--[[--
MiauDoku pure game logic (no KOReader dependencies, unit-testable).

Board cell values: 0 = empty, 1 = manual X, 2 = cat, 3 = automatic X.
Regions and solution use chars '0'-'9' then 'a' (=10), as in puzzles.lua.
]]

local Logic = {}

Logic.EMPTY, Logic.X_MANUAL, Logic.CAT, Logic.X_AUTO = 0, 1, 2, 3

Logic.LEVELS = {
    { size = 6,  name = "Fácil" },
    { size = 7,  name = "Normal" },
    { size = 8,  name = "Difícil" },
    { size = 9,  name = "Experto" },
    { size = 10, name = "Maestro" },
    { size = 11, name = "Leyenda" },
}

local function char_value(ch)
    if ch == "a" then return 10 end
    return tonumber(ch)
end
Logic.char_value = char_value

--- New game state for a puzzle table { regions=..., solution=... }.
function Logic.new_game(size, puzzle)
    local cells = {}
    for i = 1, size * size do cells[i] = Logic.EMPTY end
    return {
        size = size,
        regions = puzzle.regions,
        solution = puzzle.solution,
        cells = cells,
        hints = 0,
        seconds = 0,
        had_wrong = false,
        solved = false,
    }
end

function Logic.region_at(game, r, c) -- 1-based row/col
    return char_value(game.regions:sub((r - 1) * game.size + c, (r - 1) * game.size + c))
end

function Logic.solution_col(game, r) -- 1-based column of the cat in row r
    return char_value(game.solution:sub(r, r)) + 1
end

function Logic.is_correct_cat(game, r, c)
    return game.cells[(r - 1) * game.size + c] == Logic.CAT
        and Logic.solution_col(game, r) == c
end

local function each_attacked(game, r, c, fn)
    local n, region = game.size, Logic.region_at(game, r, c)
    for i = 1, n do
        if i ~= c then fn(r, i) end
        if i ~= r then fn(i, c) end
    end
    for rr = 1, n do
        for cc = 1, n do
            if not (rr == r and cc == c) and Logic.region_at(game, rr, cc) == region then
                fn(rr, cc)
            end
        end
    end
    for dr = -1, 1 do
        for dc = -1, 1 do
            local rr, cc = r + dr, c + dc
            if rr >= 1 and rr <= n and cc >= 1 and cc <= n and not (dr == 0 and dc == 0) then
                fn(rr, cc)
            end
        end
    end
end

local function refresh_auto_x(game, auto_x)
    for i = 1, game.size * game.size do
        if game.cells[i] == Logic.X_AUTO then game.cells[i] = Logic.EMPTY end
    end
    if not auto_x then return end
    for r = 1, game.size do
        for c = 1, game.size do
            if game.cells[(r - 1) * game.size + c] == Logic.CAT then
                each_attacked(game, r, c, function(rr, cc)
                    local idx = (rr - 1) * game.size + cc
                    if game.cells[idx] == Logic.EMPTY then
                        game.cells[idx] = Logic.X_AUTO
                    end
                end)
            end
        end
    end
end
Logic.refresh_auto_x = refresh_auto_x

--- Tap cycle: empty/auto-X -> manual X -> cat -> empty.
--- Manual X marks are never removed by the automatic-X logic.
function Logic.tap(game, r, c, auto_x)
    local idx = (r - 1) * game.size + c
    local v = game.cells[idx]
    if v == Logic.EMPTY or v == Logic.X_AUTO then
        game.cells[idx] = Logic.X_MANUAL
    elseif v == Logic.X_MANUAL then
        game.cells[idx] = Logic.CAT
    else
        game.cells[idx] = Logic.EMPTY
    end
    if game.cells[idx] == Logic.CAT and Logic.solution_col(game, r) ~= c then
        game.had_wrong = true -- para Sin errores / Ojo de lince
    end
    refresh_auto_x(game, auto_x)
    game.solved = Logic.is_solved(game)
    return game.cells[idx]
end

function Logic.cat_count(game)
    local n = 0
    for i = 1, game.size * game.size do
        if game.cells[i] == Logic.CAT then n = n + 1 end
    end
    return n
end

--- Set of "r,c" keys for cats that conflict (same row/col/region or touching).
function Logic.conflicts(game)
    local bad, cats = {}, {}
    for r = 1, game.size do
        for c = 1, game.size do
            if game.cells[(r - 1) * game.size + c] == Logic.CAT then
                cats[#cats + 1] = { r, c }
            end
        end
    end
    for i = 1, #cats do
        for j = i + 1, #cats do
            local a, b = cats[i], cats[j]
            if a[1] == b[1] or a[2] == b[2]
                or Logic.region_at(game, a[1], a[2]) == Logic.region_at(game, b[1], b[2])
                or (math.abs(a[1] - b[1]) <= 1 and math.abs(a[2] - b[2]) <= 1) then
                bad[a[1] .. "," .. a[2]] = true
                bad[b[1] .. "," .. b[2]] = true
            end
        end
    end
    return bad
end

function Logic.is_solved(game)
    if Logic.cat_count(game) ~= game.size then return false end
    for r = 1, game.size do
        if not Logic.is_correct_cat(game, r, Logic.solution_col(game, r)) then
            return false
        end
    end
    return true
end

--- ¿Mal puesto?: first cat that is not on its solution cell, or nil.
--- Does not reveal where the cat should go.
function Logic.first_wrong_cat(game)
    for r = 1, game.size do
        for c = 1, game.size do
            if game.cells[(r - 1) * game.size + c] == Logic.CAT
                and Logic.solution_col(game, r) ~= c then
                return r, c
            end
        end
    end
    return nil
end

--- Hint: place a cat on a solution cell that has none yet. Returns r,c or nil.
function Logic.hint(game, auto_x)
    for r = 1, game.size do
        local c = Logic.solution_col(game, r)
        if game.cells[(r - 1) * game.size + c] ~= Logic.CAT then
            game.cells[(r - 1) * game.size + c] = Logic.CAT
            game.hints = game.hints + 1
            refresh_auto_x(game, auto_x)
            game.solved = Logic.is_solved(game)
            return r, c
        end
    end
    return nil
end

--- Deterministic daily puzzle: { size=..., index=... } for a date table
--- { year=, month=, day= }. Same puzzle for everyone on the same day.
function Logic.daily_puzzle(date, counts)
    local days = math.floor(os.time({
        year = date.year, month = date.month, day = date.day, hour = 12,
    }) / 86400)
    local sizes = {}
    for size in pairs(counts) do sizes[#sizes + 1] = size end
    table.sort(sizes)
    local size = sizes[(days % #sizes) + 1]
    local index = (math.floor(days / #sizes) * 7 + days) % counts[size] + 1
    return size, index, days
end

--- Streak update. state: { last_day=number|nil, streak=, best= }
--- Returns new streak after solving the daily puzzle on `today` (day number).
function Logic.update_streak(state, today)
    if state.last_day == today then
        -- already counted today
    elseif state.last_day == today - 1 then
        state.streak = (state.streak or 0) + 1
        state.last_day = today
    else
        state.streak = 1
        state.last_day = today
    end
    if state.streak > (state.best or 0) then state.best = state.streak end
    return state.streak
end

-- 25 logros. img = archivo en medals/<img>.png. Las bloqueadas NO
-- muestran nombre ni descripción en la UI (secreto total).
Logic.MEDALS = {
    { id = "primer_gatito", cat = "Progreso", img = "gato", name = "Primer gatito", desc = "Resolviste tu primer puzzle" },
    { id = "coleccionista", cat = "Progreso", img = "regalo", name = "Coleccionista", desc = "Completaste 25 puzzles" },
    { id = "gatito_aplicado", cat = "Progreso", img = "flor", name = "Gatito aplicado", desc = "Completaste 50 puzzles" },
    { id = "bibliotecario", cat = "Progreso", img = "libro", name = "Bibliotecario", desc = "Completaste 100 puzzles" },
    { id = "maullido_legendario", cat = "Progreso", img = "corona", name = "Maullido legendario", desc = "Completaste 250 puzzles" },
    { id = "enciclopedia", cat = "Progreso", img = "trofeo", name = "Enciclopedia felina", desc = "Completaste los 440 puzzles" },
    { id = "sin_ayuda", cat = "Precisión", img = "estrella", name = "Sin ayuda", desc = "Completaste 10 puzzles sin pistas" },
    { id = "mente_felina", cat = "Precisión", img = "estrella-gema", name = "Mente felina", desc = "Completaste 25 puzzles sin pistas" },
    { id = "perfeccionista", cat = "Precisión", img = "corazon-huella", name = "Perfeccionista", desc = "Completaste 100 puzzles sin pistas" },
    { id = "sin_errores", cat = "Precisión", img = "caramelo", name = "Sin errores", desc = "Resolviste un puzzle sin poner ningún gato mal" },
    { id = "ojo_de_lince", cat = "Precisión", img = "pez", name = "Ojo de lince", desc = "Resolviste un Difícil sin poner ningún gato mal" },
    { id = "relampago", cat = "Velocidad", img = "rayo", name = "Relámpago", desc = "Un Fácil en menos de 1 minuto" },
    { id = "gato_veloz", cat = "Velocidad", img = "estrella-fugaz", name = "Gato veloz", desc = "Un Normal en menos de 3 minutos" },
    { id = "tormenta", cat = "Velocidad", img = "copo", name = "Tormenta", desc = "Un Difícil en menos de 5 minutos" },
    { id = "supersonica", cat = "Velocidad", img = "torii", name = "Velocidad supersónica", desc = "Batiste tu récord personal de un nivel" },
    { id = "rutina", cat = "Constancia", img = "taza", name = "Rutina gatuna", desc = "Racha de 3 días del puzzle del día" },
    { id = "patitas", cat = "Constancia", img = "huella", name = "Patitas imparables", desc = "Racha de 7 días del puzzle del día" },
    { id = "disciplinado", cat = "Constancia", img = "arbol", name = "Gato disciplinado", desc = "Racha de 14 días del puzzle del día" },
    { id = "luna_llena", cat = "Constancia", img = "luna", name = "Luna llena", desc = "Racha de 30 días del puzzle del día" },
    { id = "nueve_vidas", cat = "Constancia", img = "corazon", name = "Nueve vidas", desc = "Racha de 90 días del puzzle del día" },
    { id = "madrugador", cat = "Especiales", img = "farol", name = "Madrugador", desc = "Resolviste un puzzle antes de las 8:00" },
    { id = "buho", cat = "Especiales", img = "hoja-otono", name = "Búho nocturno", desc = "Resolviste un puzzle de madrugada" },
    { id = "curioso", cat = "Especiales", img = "montana", name = "Curioso", desc = "Jugaste en los 6 niveles" },
    { id = "explorador", cat = "Especiales", img = "rama", name = "Explorador", desc = "Resolviste al menos un puzzle de cada nivel" },
    { id = "aventura_completa", cat = "Especiales", img = "pluma", name = "Aventura completa", desc = "Completaste todos los puzzles de un nivel" },
}
Logic.MEDAL_BY_ID = {}
for _, m in ipairs(Logic.MEDALS) do Logic.MEDAL_BY_ID[m.id] = m end

-- Migra ids de medallas del sistema viejo (11) al nuevo (25).
function Logic.migrate_medals(medals)
    local map = {
        coleccionista = "gatito_aplicado", -- antes era 50 puzzles
        racha3 = "rutina", racha7 = "patitas",
        nivel_completo = "aventura_completa", record = "supersonica",
    }
    -- Ojo: "coleccionista" ahora significa 25; el viejo (50) pasa a
    -- gatito_aplicado y coleccionista se re-otorga al resolver si toca.
    local out = {}
    for id in pairs(medals or {}) do
        if map[id] then out[map[id]] = true
        elseif Logic.MEDAL_BY_ID[id] and id ~= "coleccionista" then out[id] = true end
    end
    return out
end

--- stats shape (persisted): {
---   solved = { [size] = { [index]=true } },
---   best = { [size]=seconds }, total_time = { [size]=seconds },
---   count = { [size]=n }, no_hint = n, medals = { [id]=true },
---   daily = { last_day=, streak=, best= }, played = { [size]=true },
--- }
--- ctx opcional: { hour = 0-23, had_wrong = bool }
--- Record a solved puzzle; returns list of newly earned medal ids.
function Logic.record_solve(stats, size, index, seconds, hints, counts, ctx)
    ctx = ctx or {}
    stats.solved[size] = stats.solved[size] or {}
    stats.played = stats.played or {}
    stats.played[size] = true
    local first_time = not stats.solved[size][index]
    stats.solved[size][index] = true
    local beat_record = false
    if seconds and seconds > 0 then
        if not stats.best[size] or seconds < stats.best[size] then
            beat_record = stats.best[size] ~= nil
            stats.best[size] = seconds
        end
        stats.total_time[size] = (stats.total_time[size] or 0) + seconds
        stats.count[size] = (stats.count[size] or 0) + 1
    end
    if hints == 0 and first_time then
        stats.no_hint = (stats.no_hint or 0) + 1
    end

    local total_solved, total_all, level_complete = 0, 0, false
    local levels_solved = 0
    for sz, count in pairs(counts) do
        total_all = total_all + count
        local set = stats.solved[sz] or {}
        local n = 0
        for _ in pairs(set) do n = n + 1 end
        total_solved = total_solved + n
        if n >= count then level_complete = true end
        if n >= 1 then levels_solved = levels_solved + 1 end
    end
    local levels_played = 0
    for _ in pairs(stats.played) do levels_played = levels_played + 1 end
    local streak = math.max(stats.daily.streak or 0, stats.daily.best or 0)
    local no_hint = stats.no_hint or 0

    local earned = {}
    local function award(id, cond)
        if cond and not stats.medals[id] then
            stats.medals[id] = true
            earned[#earned + 1] = id
        end
    end
    award("primer_gatito", total_solved >= 1)
    award("coleccionista", total_solved >= 25)
    award("gatito_aplicado", total_solved >= 50)
    award("bibliotecario", total_solved >= 100)
    award("maullido_legendario", total_solved >= 250)
    award("enciclopedia", total_solved >= total_all)
    award("sin_ayuda", no_hint >= 10)
    award("mente_felina", no_hint >= 25)
    award("perfeccionista", no_hint >= 100)
    award("sin_errores", ctx.had_wrong == false)
    award("ojo_de_lince", size == 8 and ctx.had_wrong == false)
    award("relampago", size == 6 and seconds ~= nil and seconds > 0 and seconds < 60)
    award("gato_veloz", size == 7 and seconds ~= nil and seconds > 0 and seconds < 180)
    award("tormenta", size == 8 and seconds ~= nil and seconds > 0 and seconds < 300)
    award("supersonica", beat_record)
    award("rutina", streak >= 3)
    award("patitas", streak >= 7)
    award("disciplinado", streak >= 14)
    award("luna_llena", streak >= 30)
    award("nueve_vidas", streak >= 90)
    award("madrugador", ctx.hour ~= nil and ctx.hour >= 5 and ctx.hour < 8)
    award("buho", ctx.hour ~= nil and ctx.hour < 5)
    award("curioso", levels_played >= 6)
    award("explorador", levels_solved >= 6)
    award("aventura_completa", level_complete)
    return earned, first_time
end

function Logic.format_time(seconds)
    if not seconds then return "—" end
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

return Logic
