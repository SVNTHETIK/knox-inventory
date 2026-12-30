-- The health tab and Casualties Undead (workshop 3805748433, mod id
-- CasualtiesUndead) - taken over from the author's Grid Character Hub.
--
-- The treatment menu comes from ISHealthPanel, including CU's options,
-- complication risks and timed actions. Only query an installed CU at
-- call time. Missing limbs and medical supplies still use its own tests.
-- The author's 19 October and 10 November revisions retired the vitals
-- chart and dropping an item on a wound.

KnoxHealthCU = KnoxHealthCU or {}
local Compat = KnoxHealthCU

-- chip colours (CU's own: red, amber, grey; stumps in its stump colours)
Compat.KIND_COLOR = {
    cu_stump_open   = {0.89, 0.28, 0.28},
    cu_stump_sealed = {0.85, 0.75, 0.40},
    cu_stump_crude  = {0.78, 0.66, 0.38},
    cu_prosthetic   = {0.55, 0.72, 0.62},
    cu_bad          = {0.86, 0.16, 0.16},
    cu_warn         = {0.92, 0.72, 0.16},
    cu_info         = {0.66, 0.67, 0.68},
}

local function api()
    local CU = CasualtiesUndead
    if type(CU) ~= "table" then return nil end
    return CU
end

function Compat.active()
    return api() ~= nil
end

local reported = false
local function guard(fn, ...)
    local ok, res = pcall(fn, ...)
    if not ok then
        if not reported then
            reported = true
            print("[Knox] Casualties Undead compat error: " .. tostring(res))
        end
        return nil
    end
    return res
end

--- Worn items CU puts on the character for amputations (cut masks, stumps,
--- prostheses) are the body: the model keeps them. Not the wheelchair.
function Compat.keepOnModel(locId)
    return string.find(locId, "^casualtiesundead:") ~= nil and locId ~= "casualtiesundead:wheelchair"
end

--- add(text, kind, severity) for each of CU's facts about this body part.
function Compat.chips(patient, bp, add)
    local CU = api()
    if not CU or not patient then return end
    guard(function()
        local L = CU.Limbs
        if L and L.anyAmputation and L.anyAmputation(patient) then
            local part = L.partName(bp)
            for _, id in ipairs(L.ORDER) do
                local e = L.entry(patient, id)
                if e and L.stumpPartName(id, e.level) == part then
                    local life = math.max(0, math.min(1, e.life or 1))
                    local key, kind, sev
                    if not e.sealed then
                        key, kind, sev = "IGUI_CU_Stump_Open", "cu_stump_open", 3
                    elseif e.prosthetic and L.isCrude(e.prosthetic) then
                        key = "IGUI_CU_Stump_Crude"
                        if life < 0.25 then kind, sev = "cu_bad", 3
                        elseif life < 0.5 then kind, sev = "cu_warn", 2
                        else kind, sev = "cu_stump_crude", 1 end
                    elseif e.prosthetic then
                        key, kind, sev = "IGUI_CU_Stump_Prosthetic", "cu_prosthetic", 1
                    else
                        key, kind, sev = "IGUI_CU_Stump_Sealed", "cu_stump_sealed", 1
                    end
                    add(getText(key, getText("IGUI_CU_Limb_" .. id), math.floor(life * 100 + 0.5)), kind, sev)
                end
            end
        end
        -- a tourniquet: it stems the bleeding and must come off before it hurts the limb
        local Tq = CU.Tourniquet
        local on = Tq and Tq.active and Tq.active(patient, bp)
        if on then
            local age = CU.worldMinutes and on.at and (CU.worldMinutes() - on.at) or 0
            local harm = Tq.damageMinutes and age >= Tq.damageMinutes()
            local name = getItemNameFromFullType("CasualtiesUndead.Tourniquet") or "Tourniquet"
            add(name, harm and "cu_bad" or "cu_warn", harm and 3 or 2)
        end
        local C = CU.Conditions
        if C and C.enabled and C.enabled() and C.atPart and CU.Terms then
            for _, entry in ipairs(C.atPart(patient, bp)) do
                local g = entry.grade or 1
                local kind = (g >= 3 and "cu_bad") or (g == 2 and "cu_warn") or "cu_info"
                add(CU.Terms.name(entry.id), kind, g >= 3 and 3 or (g == 2 and 2 or 1))
            end
        end
    end)
end

-- Treatment keys for a part, alongside the game's menu labels.
local SWALLOW = {
    diuretic = "CasualtiesUndead.Diuretic",
    anticoagulant = "CasualtiesUndead.Anticoagulant",
    antibiotics = "Base.Antibiotics",
}
--- Adds the CU keys for a body part to `keys` (kind: one status, nil: the whole part).
function Compat.treatmentKeys(patient, bp, kind, keys)
    local CU = api()
    if not CU or not patient then return end
    local all = kind == nil or string.sub(kind, 1, 3) == "cu_"
    guard(function()
        local part = BodyPartType.ToString(bp:getType())
        local L, Tq = CU.Limbs, CU.Tourniquet
        if (all or kind == "bleeding") and Tq and Tq.enabled() and Tq.PARTS[part]
                and bp:getBleedingTime() > 0 and not Tq.active(patient, bp) then
            keys["CU:tourniquet"] = true
        end
        if (all or kind == "bite" or kind == "infected") and L and CU.sandbox("Amputation", true) == true
                and L.PART[part] and L.amputationLevels(patient, part) then
            keys["CU:saw"] = true
        end
        if not all then return end
        if L and L.anyAmputation(patient) then
            for _, id in ipairs(L.ORDER) do
                local e = L.entry(patient, id)
                if e and L.stumpPartName(id, e.level) == part then
                    if not e.sealed then keys["CU:heat"] = true
                    elseif not e.prosthetic then keys["CU:prosthetic:" .. id] = true end
                end
            end
        end
        if CU.Defib and (part == "Torso_Upper" or part == "Neck") and CU.Defib.worthIt(patient) then
            keys["CU:defib"] = true
        end
        local C, Pr = CU.Conditions, CU.Procedures
        if C and C.enabled() and Pr then
            for _, id in ipairs(Pr.ORDER) do
                local spec = Pr.LIST[id]
                if spec and C.wants(patient, id) then
                    local site = spec.site
                    if type(site) == "function" then site = site(patient) end
                    if site and site:getType() == bp:getType() then keys["CU:proc:" .. id] = true end
                end
            end
            if #C.atPart(patient, bp) > 0 then
                for id in pairs(SWALLOW) do
                    if C.wants(patient, id) then keys["CU:swallow:" .. id] = true end
                end
            end
        end
    end)
end

--- Is this one of CU's items (it belongs in the health tab's kit)?
function Compat.isMedical(item)
    if not api() then return false end
    local m = item:getModule()
    return m == "CasualtiesUndead"
end

-- Status menus: CU's entries that treat a game status stay in that status' menu.
local MENU_FOR_KIND = {
    bleeding = {"ContextMenu_CU_TourniquetApply", "ContextMenu_CU_TourniquetRemove"},
    bite     = {"ContextMenu_CU_Amputate"},
}

local function labelPrefix(key)
    local s = getText(key)
    if s == key then return nil end
    local cut = string.find(s, "%", 1, true)
    if cut then s = string.sub(s, 1, cut - 1) end
    s = string.gsub(s, "%s+$", "")
    return s ~= "" and s or nil
end

function Compat.menuEntryFor(kind, name)
    local keys = api() and MENU_FOR_KIND[kind]
    if not keys or type(name) ~= "string" then return false end
    for _, key in ipairs(keys) do
        local p = labelPrefix(key)
        if p and string.sub(name, 1, #p) == p then return true end
    end
    return false
end

-- Complication risk: CU rolls for one after every treatment it knows; each such
-- entry of the menus says the chance of it for this doctor ("Remove bandage
-- (risk 6-25%)" - with a minigame it depends on how well it's played).
local RISK_VANILLA = {
    ContextMenu_Bandage           = {"ISApplyBandage", true},
    ContextMenu_Remove_Bandage    = {"ISApplyBandage", false},
    ContextMenu_Disinfect         = {"ISDisinfect"},
    ContextMenu_Stitch            = {"ISStitch", true},
    ContextMenu_Remove_Stitch     = {"ISStitch", false},
    ContextMenu_Remove_Glass      = {"ISRemoveGlass"},
    ContextMenu_Remove_Bullet     = {"ISRemoveBullet"},
    ContextMenu_Splint            = {"ISSplint", true},
    ContextMenu_Remove_Splint     = {"ISSplint", false},
    ContextMenu_Clean_Burn        = {"ISCleanBurn"},
    ContextMenu_PlantainCataplasm = {"ISPlantainCataplasm"},
    ContextMenu_ComfreyCataplasm  = {"ISComfreyCataplasm"},
    ContextMenu_GarlicCataplasm   = {"ISGarlicCataplasm"},
    ContextMenu_CU_Amputate       = {"CUAmputateAction"},
    ContextMenu_CU_Procedures     = {"CUProcedureAction"},
    ContextMenu_CU_Dose           = {"CUDoseAction"},
}

local function cuEntryAction(M, opt)
    local f = opt.onSelect
    if not f then return nil end
    if f == M.tourniquet then return "CUTourniquetAction", {remove = opt.param4 == true} end
    if f == M.cauterize then return "CUCauterizeAction", {} end
    if f == M.fitProsthetic then return "CUFitProstheticAction", {} end
    if f == M.removeProsthetic then return "CURemoveProstheticAction", {} end
    if f == M.procedure then return "CUProcedureAction", {} end
    if f == M.dose then return "CUDoseAction", {} end
    return nil
end

local function startsWithLabel(name, label)
    return name == label or string.sub(name, 1, #label + 2) == label .. " ("
end

local function riskText(CU, doctor, className, action)
    local Co = CU.Complications
    if not (Co and Co.enabled and Co.enabled() and Co.chance and Co.FOR and Co.FOR[className]) then return nil end
    local level = doctor:getPerkLevel(Perks.Doctor)
    local play = false
    if CasualtiesUndeadActions and CasualtiesUndeadActions.wouldPlay then
        play = CasualtiesUndeadActions.wouldPlay(doctor, className, action) == true
    elseif CU.minigameAllowed then
        play = CU.minigameAllowed(className, action) == true
    end
    local lo, hi
    if play then lo, hi = Co.chance(level, 1), Co.chance(level, 0)
    else lo = Co.chance(level, nil); hi = lo end
    local a, b = math.floor(lo * 100 + 0.5), math.floor(hi * 100 + 0.5)
    if b <= 0 then return nil end
    return getText("IGUI_KnoxHP_Risk") .. " " .. ((a == b) and (a .. "%") or (a .. "-" .. b .. "%"))
end

function Compat.addRisks(context, doctor)
    local CU = api()
    if not (CU and context and doctor) then return end
    guard(function()
        local labels = {}
        for key, spec in pairs(RISK_VANILLA) do
            local l = getText(key)
            if l ~= key then labels[#labels + 1] = {label = l, spec = spec} end
        end
        for _, opt in ipairs(context.options) do
            if not opt.notAvailable and type(opt.name) == "string" then
                local className, action
                if CU.Menus then className, action = cuEntryAction(CU.Menus, opt) end
                if not className then
                    for _, l in ipairs(labels) do
                        if startsWithLabel(opt.name, l.label) then
                            className = l.spec[1]
                            action = {doIt = l.spec[2] ~= false}
                            break
                        end
                    end
                end
                if className then
                    local ok, text = pcall(riskText, CU, doctor, className, action)
                    if ok and text then opt.name = opt.name .. " (" .. text .. ")" end
                end
            end
        end
    end)
end

--- Is the body part with this index gone (amputated, not even a stump)?
function Compat.isMissing(patient, index)
    local CU = api()
    if not (CU and CU.Limbs and CU.Limbs.isMissing and patient) then return false end
    return guard(function()
        if not CU.Limbs.anyAmputation(patient) then return false end
        return CU.Limbs.isMissing(patient, BodyPartType.ToString(BodyPartType.FromIndex(index))) == true
    end) == true
end

return KnoxHealthCU
