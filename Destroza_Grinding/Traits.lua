-- Destroza Grinding - Traits: how the mobs of a camp fight, from MobTraits.lua.
-- Annoying: ranged attacks, heals, crowd control, curses, diseases, poisons.
-- Good: only melee, and mobs that call others for help (they gather for you).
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
    { "Curse", "Curses", "b060ff", Icon("Interface\\Icons\\Spell_Shadow_CurseOfTounges") },
    { "Disease", "Diseases", "c08040", Icon("Interface\\Icons\\Spell_Nature_NullifyDisease") },
    { "Poison", "Poisons", "50d050", Icon("Interface\\Icons\\Spell_Nature_CorrosiveBreath") },
}
local PLAIN = { Curse = true, Disease = true, Poison = true, Ranged = true, Heal = true, Call = true }

local cache = {}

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
            local key = PLAIN[t[k]] and t[k] or "cc"
            mine[key] = mine[key] or {}
            table.insert(mine[key], key == "cc" and ("%s (%s)"):format(t[k], t[k + 1]) or t[k + 1])
        end
        for key, spells in pairs(mine) do
            by[key] = by[key] or { share = 0, text = {} }
            by[key].share = by[key].share + w
            table.insert(by[key].text, (spot.mobs[i] or "?") .. ": " .. table.concat(spells, ", "))
        end
    end
    for key, e in pairs(by) do out[key] = { share = sum > 0 and e.share / sum or 0, text = table.concat(e.text, " - ") } end
    out.unknown = sum > 0 and unknown / sum or 1
    cache[spot] = out
    return out
end

-- What the way they fight does to your pace.
--   melee: nobody stays at range; factor: 1 = an average camp
local UNSURE = 0.3
function T.Fight(spot)
    local of = T.Of(spot)
    if of.fight then return of.fight end
    local function Share(key) return of[key] and of[key].share or 0 end
    local f = { ranged = Share("Ranged"), heal = Share("Heal"), call = Share("Call") }
    f.known = #(spot.ids or {}) > 0 and of.unknown < UNSURE
    f.melee = f.known and f.ranged < 0.05
    f.calls = f.call >= MANY
    -- casters don't come to you: from +10% for none to -25% for 40% of the
    -- camp and more (fits 45K XP/h measured at the Gelkis in Desolace, 51K at the Silithid hive)
    f.rangedF = f.known and math.max(0.75, 1.1 - 0.9 * f.ranged) or 1
    f.healF = 1 - 0.25 * math.min(f.heal, 0.4)              -- interrupts and longer fights, up to -10%
    f.callF = 1 + 0.1 * math.min(1, f.call / 0.3)           -- they gather by themselves, up to +10%
    f.factor = f.rangedF * f.healF * f.callF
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
    local f = T.Fight(spot)
    if f.melee then table.insert(out, 1, "|cff60d080Full melee|r  no casters or shooters") end
    if of.Call then
        table.insert(out, 1, ("|cff60d080Calls for help|r |cffaaaaaa(%d%% of the mobs)|r  %s"):format(math.max(1, of.Call.share * 100 + 0.5), of.Call.text))
    end
    if of.unknown >= UNSURE and #(spot.ids or {}) > 0 then out[#out + 1] = "|cffaaaaaaHow the new Forever mobs here fight is not known.|r" end
    return out
end
