-- Destroza Grinding - Traits: which camps have annoying mobs (crowd control,
-- curses, diseases, poisons), from the spells in MobTraits.lua
local _, ns = ...

local T = {}
ns.Traits = T

local MANY = 0.2                -- marked in the list when this part of the camp does it

local function Icon(path) return "|T" .. path .. ":13:13:0:0:64:64:5:59:5:59|t" end
-- key, name, colour, icon
T.KINDS = {
    { "cc", "Crowd control", "ff7040", Icon("Interface\\Icons\\Spell_Frost_Stun") },
    { "Curse", "Curses", "b060ff", Icon("Interface\\Icons\\Spell_Shadow_CurseOfTounges") },
    { "Disease", "Diseases", "c08040", Icon("Interface\\Icons\\Spell_Nature_NullifyDisease") },
    { "Poison", "Poisons", "50d050", Icon("Interface\\Icons\\Spell_Nature_CorrosiveBreath") },
}
local PLAIN = { Curse = true, Disease = true, Poison = true }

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
    if of.unknown >= 0.3 and #(spot.ids or {}) > 0 then out[#out + 1] = "|cffaaaaaaThe spells of the new Forever mobs here are not known.|r" end
    return out
end
