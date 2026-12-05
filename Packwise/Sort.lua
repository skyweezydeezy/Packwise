local _, PW = ...

-- Pure sorting and grouping. Nothing here touches the game, so it can be
-- tested outside WoW (see tests/test_sort.lua).
--
-- An item is one occupied bag slot:
--   bag, slot, itemID, count, quality, name, classID, itemLevel,
--   sellPrice (copper each), noValue, loaded (item details known)
-- Classify adds: action ("auction" | "vendor" | "keep"), value (copper for
-- the whole stack by that action), reason, chosen.

local Sort = {}
PW.Sort = Sort

Sort.SECTIONS = {
    {key = "auction", label = "Auction"},
    {key = "vendor", label = "Vendor"},
    {key = "keep", label = "Keep"},
}

local HEARTHSTONE = 6948

-- Order of kinds in the Keep section: things you reach for most come first.
local KIND_ORDER = {
    [12] = 1,  -- quest
    [0] = 2,   -- consumables
    [2] = 3,   -- weapons
    [4] = 4,   -- armor
    [7] = 5,   -- trade goods
    [5] = 6,   -- reagents
    [3] = 7,   -- gems
    [8] = 8,   -- enhancements
    [9] = 9,   -- recipes
    [6] = 10,  -- projectiles
    [11] = 11, -- quivers
    [1] = 12,  -- containers
    [13] = 13, -- keys
    [15] = 14, -- miscellaneous
}

-- Without Coinwise: gray items with a vendor price are vendored, the rest kept.
function Sort.Fallback(item)
    local each = (item.noValue and 0) or item.sellPrice or 0
    if item.loaded and item.quality == 0 and each > 0 then
        return "vendor", each * (item.count or 1), "Gray item: vendors pay " .. (PW.Money and PW.Money(each * (item.count or 1)) or each)
    end
    return "keep", 0, nil
end

-- Attaches an action and value to every item. decide(item) may return a
-- Coinwise decision table or nil, in which case the fallback applies.
function Sort.Classify(items, decide)
    for _, item in ipairs(items) do
        local decision = decide and decide(item)
        if decision and decision.action then
            item.action, item.value = decision.action, decision.value or 0
            item.reason, item.chosen = decision.reason, decision.chosen
            item.needsPrice = decision.needsPrice
        else
            item.action, item.value, item.reason = Sort.Fallback(item)
            item.chosen, item.needsPrice = false, false
        end
    end
    return items
end

local function stable(a, b)
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

-- Highest value first; equal items stay together, fullest stack first.
function Sort.ByValue(a, b)
    if a.value ~= b.value then return a.value > b.value end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    if a.count ~= b.count then return a.count > b.count end
    return stable(a, b)
end

-- Grouped by kind, best quality first, then by name.
function Sort.ByKind(a, b)
    local ah, bh = a.itemID == HEARTHSTONE, b.itemID == HEARTHSTONE
    if ah ~= bh then return ah end
    if a.loaded ~= b.loaded then return a.loaded end
    local ak, bk = KIND_ORDER[a.classID] or 50, KIND_ORDER[b.classID] or 50
    if ak ~= bk then return ak < bk end
    local aq, bq = a.quality or 1, b.quality or 1
    if aq ~= bq then return aq > bq end
    local al, bl = a.itemLevel or 0, b.itemLevel or 0
    if al ~= bl then return al > bl end
    local an, bn = a.name or "", b.name or ""
    if an ~= bn then return an < bn end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    if a.count ~= b.count then return a.count > b.count end
    return stable(a, b)
end

-- Builds the sections to draw. With split off everything is one list.
-- Returns a list of {key, label, items, total}; empty sections are left out.
function Sort.Build(items, split)
    if not split then
        local all = {}
        for index, item in ipairs(items) do all[index] = item end
        table.sort(all, Sort.ByKind)
        if #all == 0 then return {} end
        return {{key = "all", label = "Bags", items = all, total = 0}}
    end
    local byKey = {}
    for _, section in ipairs(Sort.SECTIONS) do byKey[section.key] = {} end
    for _, item in ipairs(items) do
        local list = byKey[item.action] or byKey.keep
        list[#list + 1] = item
    end
    local sections = {}
    for _, section in ipairs(Sort.SECTIONS) do
        local list = byKey[section.key]
        if #list > 0 then
            table.sort(list, section.key == "keep" and Sort.ByKind or Sort.ByValue)
            local total = 0
            if section.key ~= "keep" then
                for _, item in ipairs(list) do total = total + (item.value or 0) end
            end
            sections[#sections + 1] = {key = section.key, label = section.label, items = list, total = total}
        end
    end
    return sections
end

-- Plans one restack move: the smallest partial stack of an item onto the
-- largest partial stack of the same item. Returns from, to (items) or nil.
function Sort.NextRestack(items, maxStackOf)
    local partial = {}
    for _, item in ipairs(items) do
        local max = maxStackOf(item.itemID) or 1
        if max > 1 and item.count < max and not item.locked then
            local list = partial[item.itemID]
            if not list then
                list = {}
                partial[item.itemID] = list
            end
            list[#list + 1] = item
        end
    end
    local bestFrom, bestTo
    for _, list in pairs(partial) do
        if #list > 1 then
            table.sort(list, function(a, b)
                if a.count ~= b.count then return a.count > b.count end
                return stable(a, b)
            end)
            local to, from = list[1], list[#list]
            if not bestFrom or stable(to, bestTo) then bestFrom, bestTo = from, to end
        end
    end
    return bestFrom, bestTo
end

return Sort
