-- Destroza Grinding - Traits: how the mobs of a camp fight, from MobTraits.lua.
-- Annoying: ranged attacks, heals, crowd control, stealth, and curses, diseases and
-- poisons that your class feels.
-- Good: only melee, and mobs that call others for help (they gather for you).
-- Tough: how much damage they take before they die, from health and armor.
local _, ns = ...

local T = {}
ns.Traits = T

local MANY = 0.2                -- marked in the list when this part of the camp does it

local function Icon(path) return "|T" .. path .. ":13:13:0:0:64:64:5:59:5:59|t" end
-- key, name, colour, icon
T.KINDS = {
    { "Ranged", "Ranged attacks", "ff9a50", Icon("Interface\\Icons\\Spell_Fire_FlameBolt") },
    { "Heal", "Heals", "fff080", Icon("Interface\\Icons\\Spell_Holy_Heal") },
    { "cc", "Crowd control", "ff7040", Icon("Interface\\Icons\\Spell_Frost_Stun") },
    { "Stealth", "Stealth", "9fb4d8", Icon("Interface\\Icons\\Ability_Stealth") },
    { "Curse", "Curses", "b060ff", Icon("Interface\\Icons\\Spell_Shadow_CurseOfTounges") },
    { "Disease", "Diseases", "c08040", Icon("Interface\\Icons\\Spell_Nature_NullifyDisease") },
    { "Poison", "Poisons", "50d050", Icon("Interface\\Icons\\Spell_Nature_CorrosiveBreath") },
}
local PLAIN = { Curse = true, Disease = true, Poison = true, Ranged = true, Heal = true, Stealth = true, Call = true, Flee = true, Root = true }

-- "Disease" in the data: everybody feels it. "Disease-P": only who fights with
-- weapons, "Disease-M": only who uses mana, "Disease-": nobody.
local WEAPON = { WARRIOR = true, ROGUE = true, HUNTER = true, PALADIN = true, SHAMAN = true, DRUID = true }
local NO_MANA = { WARRIOR = true, ROGUE = true }
local function Kind(key)
    local class = select(2, UnitClass("player"))
    if key == "Silence" and NO_MANA[class] then return "minor" end
    local kind, who = key:match("^(%a+)%-(%a*)$")
    if not kind then return PLAIN[key] and key or "cc" end
    if who == "P" and WEAPON[class] or who == "M" and not NO_MANA[class] then return kind end
    return "minor"
end

local UNSURE = 0.3              -- so much of the camp not known: say nothing for sure
local FEW = 0.05                -- less than this part of the camp does not matter
local cache = {}

-- Health and armor of a mob, 1 = the usual mob of its level; nil = not known.
-- Classic data, but the health you have seen in the game counts more.
function T.Tough(id)
    local t = ns.MOB_TOUGH[id]
    if not t then return nil end
    local seen = ns.db.mobHealth[id]
    return t[1] / 100 * (seen or 1)
end

local function Plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

-- Your target: does it have the health the Classic data says? Kept as a factor.
-- Called on every new target while you measure a spot.
function T.Look()
    local guid, health, level = UnitGUID("target"), UnitHealthMax("target"), UnitLevel("target")
    if not (Plain(guid) and Plain(health) and Plain(level)) or type(guid) ~= "string" then return end
    local id = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    local t = id and ns.MOB_TOUGH[id]
    if not t or level < 1 or health <= 100 then return end
    local f = math.floor(health / (t[2] * 1.06 ^ (level - t[3])) * 20 + 0.5) / 20      -- in steps of 5%
    if f < 0.3 or f > 4 then return end
    if f == 1 then f = nil end
    if ns.db.mobHealth[id] ~= f then
        ns.db.mobHealth[id] = f
        cache = {}
    end
end

-- { cc = { share, text }, Curse = ..., unknown = part of the camp nobody knows }
function T.Of(spot)
    if cache[spot] then return cache[spot] end
    local out, mix, sum, unknown = {}, ns.CAMP_MIX[spot.id], 0, 0
    local by = {}
    for i, id in ipairs(spot.ids or {}) do
        local w = mix and mix[i] or 1
        sum = sum + w
        local t = ns.MOB_TRAITS[id]
        if t == false then unknown = unknown + w end
        local mine = {}
        for k = 1, t and #t or 0, 2 do
            local key = Kind(t[k])
            mine[key] = mine[key] or {}
            table.insert(mine[key], (key == "cc" or key == "Root") and ("%s (%s)"):format(t[k], t[k + 1]) or t[k + 1])
        end
        for key, spells in pairs(mine) do
            by[key] = by[key] or { share = 0, text = {}, mobs = {} }
            by[key].share, by[key].mobs[id] = by[key].share + w, w
            table.insert(by[key].text, (spot.mobs[i] or "?") .. ": " .. table.concat(spells, ", "))
        end
    end
    local function Share(key) return by[key] and sum > 0 and by[key].share / sum or 0 end
    -- webs and nets only hurt when a mob stays away from you: a caster, or one
    -- that runs for help. Otherwise they count as nothing.
    if by.Root and (unknown >= UNSURE * sum or Share("Ranged") >= FEW or Share("Flee") >= FEW) then
        local cc = by.cc or { share = 0, text = {}, mobs = {} }
        for id, w in pairs(by.Root.mobs) do if not cc.mobs[id] then cc.share = cc.share + w end end
        for _, line in ipairs(by.Root.text) do table.insert(cc.text, line) end
        by.cc, by.Root = cc, nil
    end
    for key, e in pairs(by) do out[key] = { share = sum > 0 and e.share / sum or 0, text = table.concat(e.text, " - ") } end
    out.unknown = sum > 0 and unknown / sum or 1
    local tough, n = 0, 0
    for i, id in ipairs(spot.ids or {}) do
        local v, w = T.Tough(id), mix and mix[i] or 1
        if v then tough, n = tough + v * w, n + w end
    end
    if n > 0 and n >= sum / 2 then out.tough = tough / n end
    cache[spot] = out
    return out
end

-- Another class feels other things (the website changes it)
function T.Reset() cache = {} end

-- What the way they fight does to your pace.
--   melee: nobody stays at range; factor: 1 = an average camp
local MANY_RANGED = 0.2
function T.Fight(spot)
    local of = T.Of(spot)
    if of.fight then return of.fight end
    local function Share(key) return of[key] and of[key].share or 0 end
    local f = { ranged = Share("Ranged"), heal = Share("Heal"), call = Share("Call") }
    f.known = #(spot.ids or {}) > 0 and of.unknown < UNSURE
    f.melee = f.known and f.ranged < FEW
    f.calls = f.call >= MANY
    -- casters don't come to you: minus half their part of the camp, +25% for
    -- none. A few of them take the bonus away bit by bit: gone at 20%.
    local bonus = f.known and math.max(0, math.min(1, (MANY_RANGED - f.ranged) / (MANY_RANGED - FEW))) or 0
    f.meleeF, f.shootF = 1 + 0.25 * bonus, 1 - 0.5 * (f.melee and 0 or f.ranged)
    f.rangedF = f.meleeF * f.shootF
    -- heals -25%, calls for help +25%: in full when the list marks the camp
    -- for it, less when only few of its mobs do it
    f.healF = 1 - 0.25 * math.min(1, f.heal / MANY)
    f.callF = 1 + 0.25 * math.min(1, f.call / MANY)
    -- about half of the time goes into the fights themselves: twice as tough
    -- takes half as long again
    f.toughF = of.tough and math.max(0.75, math.min(1.25, 1 - 0.5 * (of.tough - 1))) or 1
    f.factor = f.rangedF * f.healF * f.callF * f.toughF
    of.fight = f
    return f
end

-- Icons for the list; nil when hardly any mob is annoying
function T.Annoying(spot)
    local of, icons = T.Of(spot), {}
    for _, k in ipairs(T.KINDS) do
        if of[k[1]] and of[k[1]].share >= MANY then icons[#icons + 1] = k[4] end
    end
    return #icons > 0 and table.concat(icons, " ") or nil
end

-- Lines for the details and the tooltip
function T.Lines(spot)
    local of, out = T.Of(spot), {}
    for _, k in ipairs(T.KINDS) do
        local e = of[k[1]]
        if e then
            out[#out + 1] = ("%s |cff%s%s|r |cffaaaaaa(%d%% of the mobs)|r  %s"):format(k[4], k[3], k[2], math.max(1, e.share * 100 + 0.5), e.text)
        end
    end
    if of.minor then
        out[#out + 1] = ("|cffaaaaaaHardly matters for you: %s|r"):format(of.minor.text)
    end
    if of.Root then
        out[#out + 1] = ("|cffaaaaaaHarmless here: %s. All are melee and nobody runs away.|r"):format(of.Root.text)
    end
    local f = T.Fight(spot)
    if f.melee then table.insert(out, 1, "|cff60d080Full melee|r  no casters or shooters") end
    if of.Call then
        table.insert(out, 1, ("|cff60d080Calls for help|r |cffaaaaaa(%d%% of the mobs)|r  %s"):format(math.max(1, of.Call.share * 100 + 0.5), of.Call.text))
    end
    if of.tough and math.abs(of.tough - 1) >= 0.1 then
        table.insert(out, 1, ("%s|r  %d%% %s health and armor than usual at their level"):format(of.tough < 1 and "|cff60d080Squishy" or "|cffff9a50Tanky",
            math.abs(of.tough - 1) * 100 + 0.5, of.tough < 1 and "less" or "more"))
    end
    if of.unknown >= UNSURE and #(spot.ids or {}) > 0 then out[#out + 1] = "|cffaaaaaaHow the new Forever mobs here fight is not known.|r" end
    return out
end
