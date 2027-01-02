-- Destroza Grinding website - api: what the page asks the addon's code.
-- WEB.call(name, json) -> json
local ns = WEB.ns
local E, T = ns.Engine, ns.Traits
local A = {}

-------------------------------------------------------------------------------
-- JSON
-------------------------------------------------------------------------------
local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function Encode(v, out)
    local t = type(v)
    if t == "table" then
        if #v > 0 or next(v) == nil and not v.__object then
            out[#out + 1] = "["
            for i = 1, #v do
                if i > 1 then out[#out + 1] = "," end
                Encode(v[i], out)
            end
            out[#out + 1] = "]"
        else
            out[#out + 1] = "{"
            local first = true
            for k, x in pairs(v) do
                if k ~= "__object" and type(x) ~= "function" then
                    if not first then out[#out + 1] = "," end
                    first = false
                    Encode(tostring(k), out)
                    out[#out + 1] = ":"
                    Encode(x, out)
                end
            end
            out[#out + 1] = "}"
        end
    elseif t == "number" then out[#out + 1] = (v ~= v or v == math.huge or v == -math.huge) and "null" or ("%.10g"):format(v)
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "string" then out[#out + 1] = '"' .. v:gsub('[%c"\\]', function(c) return ESC[c] or " " end) .. '"'
    else out[#out + 1] = "null" end
end

local function Decode(s)
    local i = 1
    local Value
    local function Space() i = s:find("[^%s]", i) or #s + 1 end
    local function Text()
        local out = {}
        i = i + 1
        while true do
            local a, b = s:find('["\\]', i)
            assert(a, "bad text")
            out[#out + 1] = s:sub(i, a - 1)
            if s:sub(a, a) == '"' then i = a + 1 return table.concat(out) end
            local c = s:sub(a + 1, a + 1)
            if c == "u" then
                local n = tonumber(s:sub(a + 2, a + 5), 16)
                out[#out + 1] = n < 128 and string.char(n) or "?"
                i = a + 6
            else
                out[#out + 1] = ({ n = "\n", t = "\t", r = "\r" })[c] or c
                i = a + 2
            end
        end
    end
    function Value()
        Space()
        local c = s:sub(i, i)
        if c == "{" then
            local t = {}
            i = i + 1
            Space()
            if s:sub(i, i) == "}" then i = i + 1 return t end
            while true do
                Space()
                local k = Text()
                Space()
                i = i + 1
                t[k] = Value()
                Space()
                i = i + 1
                if s:sub(i - 1, i - 1) == "}" then return t end
            end
        elseif c == "[" then
            local t = {}
            i = i + 1
            Space()
            if s:sub(i, i) == "]" then i = i + 1 return t end
            while true do
                t[#t + 1] = Value()
                Space()
                i = i + 1
                if s:sub(i - 1, i - 1) == "]" then return t end
            end
        elseif c == '"' then return Text()
        elseif s:sub(i, i + 3) == "true" then i = i + 4 return true
        elseif s:sub(i, i + 4) == "false" then i = i + 5 return false
        elseif s:sub(i, i + 3) == "null" then i = i + 4 return nil
        end
        local a, b = s:find("^-?[%d.eE+-]+", i)
        assert(a, "bad value")
        i = b + 1
        return tonumber(s:sub(a, b))
    end
    return Value()
end

-------------------------------------------------------------------------------
-- The character and the settings
-------------------------------------------------------------------------------
-- { level, class, side = "A"/"H", bonus = { key = false }, layers, vendor, aoe }
function A.setup(o)
    WEB.level, WEB.class, WEB.faction = o.level, o.class, o.side == "A" and "Alliance" or "Horde"
    ns.levelNow, ns.viewSide = o.level, nil
    ns.cdb.aoe = o.aoe
    ns.db.bonus = o.bonus or {}
    ns.db.filters.high = o.high == true
    ns.db.layers = { on = (o.layers or 0) > 0, perHour = o.layers and o.layers > 0 and o.layers or 10 }
    ns.db.gold.source = o.vendor and ns.Gold.VENDOR or ns.Gold.AUCTION
    T.Reset()
    local p = E.Pace()
    return { fast = p.fast, slow = p.slow, aoe = p.aoe and true or false, measured = p.measured and true or false }
end

function A.bonuses()
    local out = {}
    for i, b in ipairs(E.BONUS) do out[i] = { name = b[1], key = b[2], tip = b[3] } end
    return out
end

-- Everything about the spots that does not depend on the level
function A.spots()
    local out = {}
    for i, s in ipairs(ns.SPOTS) do
        local f, tags = T.Fight(s), {}
        for k, v in pairs(s.tags or {}) do if v then tags[#tags + 1] = k end end
        local mix, total, mobs = ns.CAMP_MIX[s.id], 0, {}
        for k, id in ipairs(s.ids or {}) do total = total + (mix and mix[k] or 1) end
        for k, name in ipairs(s.mobs or {}) do
            local id = s.ids and s.ids[k]
            mobs[k] = { name = name, id = id, share = id and total > 0 and (mix and mix[k] or 1) / total or nil }
        end
        local bad = {}
        for _, k in ipairs(T.KINDS) do
            local e = T.Of(s)[k[1]]
            if e and e.share >= 0.2 then bad[#bad + 1] = k[1] end
        end
        out[i] = { id = s.id, name = s.name, map = s.map, zone = ns.ZoneName(s.map), x = s.x, y = s.y, side = s.side, lo = s.lo, hi = s.hi, avg = s.avg,
            n = s.n, whole = s.whole, parts = s.parts, resp = s.resp, kph = s.kph, xph = s.xph, gph = s.gph, rich = ns.Loot.IsGood(s) and true or false, tags = tags, mobs = mobs, note = s.note, cave = E.IsCave(s) and true or false, ore = select(2, E.Ore(s)),
            melee = f.melee and true or false, calls = f.calls and true or false, bad = bad, annoying = T.Annoying(s) ~= nil }
    end
    return out
end

-- Points of every spot for the levels lo to hi: { { id, points at each level, xp an hour at each level }, ... }
local function Top(level, opt)
    local top, side = 0, ns.Side()
    for _, s in ipairs(ns.SPOTS) do
        if E.Allowed(s, side, {}) then top = math.max(top, (E.Score(s, level, opt))) end
    end
    return top
end

function A.points(o)
    local opt, tops, out = { pace = E.Pace(), plain = true }, {}, {}
    for lv = o.lo, o.hi do tops[lv] = Top(lv, opt) end
    local side = ns.Side()
    for _, s in ipairs(ns.SPOTS) do
        if s.side == "B" or s.side == side then
            local p, xp, any = {}, {}, false
            for lv = o.lo, o.hi do
                local sc, parts = E.Score(s, lv, opt)
                p[#p + 1] = math.min(100, math.floor(sc / math.max(tops[lv], 1) * 100 + 0.5))
                xp[#xp + 1] = math.floor(parts and parts.xph or 0)
                if sc > 0 then any = true end
            end
            if any then out[#out + 1] = { s.id, p, xp } end
        end
    end
    return out
end

local function Clean(text) return (text:gsub("|T.-|t%s*", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- One spot at one level
function A.detail(o)
    local s, level = E.Find(o.id), o.level
    local opt = { pace = E.Pace(), plain = true }
    local sc, p = E.Score(s, level, opt)
    local out = { points = math.min(100, math.floor(sc / math.max(Top(level, opt), 1) * 100 + 0.5)), fit = E.Fit(s, level), lines = {}, kinds = {} }
    if p then
        local f = p.fight or {}
        out.parts = { xp = p.xp, high = p.high, above = p.above, kills = p.kills, pace = p.pace, aoe = p.aoe and true or false, clear = p.clear, supply = p.supply, full = p.full and true or false,
            layered = p.layered, xph = p.xph, cave = f.caveF, measured = p.measured and true or false, melee = f.melee and true or false, ranged = f.ranged,
            rangedF = f.rangedF, healF = f.healF, callF = f.callF, toughF = f.toughF, wayF = f.wayF, way = f.way, tip = s.tags.tip and true or false,
            own = p.own and { time = p.own.time, kills = p.own.kills, share = p.own.share } or nil }
    end
    local of = T.Of(s)
    for _, k in ipairs(T.KINDS) do
        local e = of[k[1]]
        if e then out.kinds[#out.kinds + 1] = { kind = k[1], share = e.share, text = Clean(e.text) } end
    end
    out.minor, out.root = of.minor and Clean(of.minor.text), of.Root and Clean(of.Root.text)
    out.call = of.Call and { share = of.Call.share, text = Clean(of.Call.text) } or nil
    out.tough = of.tough
    local g = ns.Loot.Guess(s)
    if g then
        out.gold = { gold = g.gold, lucky = g.lucky, kills = g.kills, top = {} }
        for i, e in ipairs(g.top) do if i <= 12 then out.gold.top[i] = { id = e.id, name = e.name, rate = e.rate, each = e.each, share = e.share, auction = e.auction and true or false } end end
    end
    out.quests = {}
    for _, e in ipairs(ns.Quests.ForSpot(s, level)) do
        local q = e.q
        out.quests[#out.quests + 1] = { id = e.id, name = q.n, level = q.l, req = q.r, xp = q.xp, giver = q.g, zone = q.m and ns.ZoneName(q.m), map = q.m, x = q.x, y = q.y, text = q.t,
            first = e.first and (ns.QUESTS[e.first] and ns.QUESTS[e.first].n or ns.QUEST_NAMES[e.first]) or nil, elite = q.e and true or nil }
    end
    local fm, yards = E.Flight(s)
    if fm then out.flight = { name = fm.name, x = fm.x, y = fm.y, yards = yards } end
    return out
end

-------------------------------------------------------------------------------
-- Route: the addon's own planner
-------------------------------------------------------------------------------
local function RouteState()
    local out, R = { pieces = {}, start = ns.Route.Start() }, ns.Route
    for i, p in ipairs(R.Pieces()) do
        out.pieces[i] = { from = p.from, to = p.to, id = p.spot and p.spot.id, good = p.good, auto = p.stop and p.stop.auto and true or false }
    end
    out.text = #R.List() > 0 and R.Export() or ""
    return out
end

function A.route(o)
    local R = ns.Route
    if o.start then R.SetStart(o.start) end
    if o.load then
        ns.cdb.route = {}
        for id, from, auto in o.load:gmatch("([%d%-]+)@(%d+)(a?)") do
            if E.Find(id) then table.insert(ns.cdb.route, { id = id, from = tonumber(from), auto = auto == "a" or nil }) end
        end
    end
    ns.db.favs = {}
    for _, id in ipairs(o.favs or {}) do ns.db.favs[id] = true end
    if o["do"] == "suggest" then R.Suggest()
    elseif o["do"] == "clear" then R.Clear()
    elseif o["do"] == "remove" then R.Remove(o.id)
    elseif o["do"] == "add" then R.Add(E.Find(o.id), o.from)
    elseif o["do"] == "from" then
        local stop = R.Has(o.id)
        if stop then R.SetFrom(stop, o.from) end
    elseif o["do"] == "use" then
        for _, p in ipairs(R.Pieces()) do if p.from == o.from then R.Use(E.Find(o.id), p) break end end
    end
    return RouteState()
end

function A.choices(o)
    for _, p in ipairs(ns.Route.Pieces()) do
        if p.from == o.from then
            local out = {}
            for i, c in ipairs(ns.Route.Choices(p)) do out[i] = { id = c.spot.id, points = c.points } end
            return out
        end
    end
    return {}
end

-------------------------------------------------------------------------------
-- Dungeons: the quests of every dungeon for a fresh character of this level
-------------------------------------------------------------------------------
function A.dungeons(o)
    local D = ns.Dungeons
    local who, out = { level = o.level, side = o.side, plan = false, fresh = true, skip = {} }, {}
    for _, id in ipairs(o.skip or {}) do who.skip[id] = true end
    for _, id in ipairs(o.keep or {}) do who.skip[id] = false end
    for i, e in ipairs(D.List(who)) do
        local d, s, quests = e.d, e.sum, {}
        for k, x in ipairs(e.list) do
            local q, others = x.q, {}
            for _, id in ipairs(q.run or {}) do for _, z in ipairs(ns.DUNGEONS) do if z.id == id and id ~= d.id then others[#others + 1] = z.n end end end
            local function Place(name, m, px, py, inside)
                return name and { name = name, map = m, zone = m and ns.ZoneName(m) or nil, x = px, y = py, inside = inside and true or nil } or nil
            end
            quests[k] = { id = x.id, name = q.n, level = q.l, req = q.r, xp = x.xp, est = x.est and true or nil, kind = x.kind, state = x.state, text = q.t,
                from = Place(q.g, q.m, q.x, q.y, q.d), to = Place(q.e, q.em, q.ex_, q.ey, q.ed), item = q.i,
                first = x.first and ns.DQUESTS[x.first] and ns.DQUESTS[x.first].n or nil, share = D.Shareable(x.id, who),
                again = x.again and true or nil, skip = x.skip and true or nil, hint = x.hint and true or nil, why = x.why, same = x.same and true or nil, others = #others > 0 and others or nil }
        end
        out[i] = { id = d.id, name = d.n, lo = d.lo, hi = d.hi, map = d.m, zone = d.m and ns.ZoneName(d.m) or nil, x = d.x, y = d.y, quests = quests, sum = s }
    end
    return out
end

-------------------------------------------------------------------------------
-- Consumables and enchants
-------------------------------------------------------------------------------
function A.prepinfo()
    local P, roles, setups = ns.Prep, {}, {}
    for i, r in ipairs(P.ROLES) do roles[i] = { key = r.key, name = r.name } end
    for i, s in ipairs(P.SETUPS) do if i > 1 then setups[#setups + 1] = s end end
    local limits = {}
    for i, l in ipairs(P.LIMITS) do limits[i] = l[1] end
    return { roles = roles, setups = setups, limits = limits, hours = P.HOURS, deaths = P.DEATHS }
end

local function Prep(o)
    local P, d = ns.Prep, ns.db.prep
    local c = P.Char()
    c.role, c.gourmand = o.role, o.gourmand
    c.on, c.pick, c.ench, c.enchPick = o.on or {}, o.pick or {}, o.ench or {}, o.enchPick or {}
    d.hours, d.deaths, d.buffLimit, d.enchLimit, d.setup, d.scrolls = o.hours, o.deaths, o.buffLimit, o.enchLimit, o.setup, o.scrolls
    return P
end

function A.consumables(o)
    local P, out = Prep(o), {}
    for i, r in ipairs(P.Consumables(o.level)) do
        local opts = {}
        for k, e in ipairs(r.options) do if k <= 12 or e == r.e then opts[#opts + 1] = { id = e.c.id, name = e.c.n, level = e.c.l, need = e.need, each = e.each, cost = e.cost } end end
        out[i] = { key = r.key, line = r.line, name = r.name, on = r.on, active = r.active and true or false, covered = r.covered, tooDear = r.tooDear and true or false,
            id = r.e.c.id, item = r.e.c.n, need = r.e.need, each = r.e.each, cost = r.e.cost, minutes = P.Minutes(r.e.c), options = opts }
    end
    return { role = P.Role().key, rows = out }
end

function A.enchants(o)
    local P, out = Prep(o), {}
    for i, r in ipairs(P.Enchants(o.level)) do
        local opts = {}
        for k, e in ipairs(r.options) do
            if k <= 10 or e == r.o then
                opts[#opts + 1] = { id = e.e.s or e.e.id, item = e.e.s == nil, name = e.e.n, text = e.text, cost = e.cost, unknown = e.unknown, mats = e.e.m, picked = e == r.o }
            end
        end
        out[i] = { key = r.key, name = r.name, on = r.on, active = r.active and true or false, tooDear = r.tooDear and true or false, options = opts }
    end
    return { role = P.Role().key, rows = out }
end

-------------------------------------------------------------------------------
-- Your saved file: WTF/Account/.../<character>/SavedVariables/Destroza_Grinding.lua
-------------------------------------------------------------------------------
function A.measure(o)
    if not o.text then
        ns.cdb.stats = {}
        return { spots = {} }
    end
    local box = {}
    local run, err = loadstring(o.text)
    if not run then return { error = err } end
    setfenv(run, box)
    if not pcall(run) then return { error = "not a saved file" } end
    local c = box.Destroza_GrindingCharDB
    if type(c) ~= "table" then return { error = box.Destroza_GrindingDB and "account" or "other" } end
    ns.cdb.stats = {}
    local out = { spots = {}, aoe = c.aoe, route = nil }
    for id, st in pairs(type(c.stats) == "table" and c.stats or {}) do
        local s = E.Find(ns.MERGED[id] or id)
        if s and type(st) == "table" and (st.time or 0) > 0 and (st.kills or 0) > 0 and st.lt then
            ns.cdb.stats[s.id] = st
            out.level = math.max(out.level or 0, st.level or 0)
            out.spots[#out.spots + 1] = { id = s.id, time = st.time, kills = st.kills, xp = st.xp, level = st.level, counts = ns.Session.Measured(s.id) ~= nil }
        end
    end
    local parts = {}
    for _, s in ipairs(type(c.route) == "table" and c.route or {}) do parts[#parts + 1] = s.id .. "@" .. s.from .. (s.auto and "a" or "") end
    out.route = table.concat(parts, ",")
    return out
end

function WEB.call(name, text)
    local ok, res = pcall(function() return A[name](Decode(text or "{}") or {}) end)
    local out = {}
    Encode(ok and { ok = res } or { error = tostring(res) }, out)
    return table.concat(out)
end
