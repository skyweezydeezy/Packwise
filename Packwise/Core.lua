local addonName, PW = ...

PW.ACCENT = "|cffb98cff"

function PW.Say(message)
    print(PW.ACCENT .. "Packwise|r  " .. message)
end

function PW.Money(copper)
    copper = math.max(0, math.floor((copper or 0) + 0.5))
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = string.format("|cffffd700%dg|r", gold) end
    if silver > 0 then parts[#parts + 1] = string.format("|cffd8d8e0%ds|r", silver) end
    if gold == 0 and (rest > 0 or #parts == 0) then parts[#parts + 1] = string.format("|cffeda55f%dc|r", rest) end
    return table.concat(parts, " ")
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local handlers = {}
local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
    for _, handler in ipairs(handlers[event]) do handler(event, ...) end
end)

-- Some events exist on only one client flavor; registering an unknown one is an error.
function PW.On(event, handler)
    if not handlers[event] then
        if not pcall(events.RegisterEvent, events, event) then return false end
        handlers[event] = {}
    end
    table.insert(handlers[event], handler)
    return true
end

---------------------------------------------------------------------------
-- Bags
---------------------------------------------------------------------------

local Container = C_Container or {}
local getItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local getNumSlots = Container.GetContainerNumSlots or GetContainerNumSlots
local getNumFree = Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
local pickup = Container.PickupContainerItem or PickupContainerItem

PW.Pickup = pickup

function PW.FirstBag() return 0 end

function PW.LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

function PW.NumSlots(bag)
    return getNumSlots(bag) or 0
end

function PW.SlotInfo(bag, slot)
    if Container.GetContainerItemInfo then
        local info = Container.GetContainerItemInfo(bag, slot)
        if info and info.itemID then return info end
        return nil
    end
    local texture, count, locked, quality, _, _, link, _, noValue, itemID = GetContainerItemInfo(bag, slot)
    if not texture or not itemID then return nil end
    return {
        iconFileID = texture, stackCount = count, isLocked = locked, quality = quality,
        hyperlink = link, hasNoValue = noValue, itemID = itemID,
    }
end

local itemCache = {}

function PW.ItemInfo(itemID)
    local cached = itemCache[itemID]
    if cached then return cached end
    local name, _, quality, itemLevel, _, _, _, maxStack, _, _, sellPrice, classID, subclassID = getItemInfo(itemID)
    if not name then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
        return nil
    end
    cached = {
        name = name, quality = quality, itemLevel = itemLevel, maxStack = maxStack or 1,
        sellPrice = sellPrice or 0, classID = classID, subclassID = subclassID,
    }
    itemCache[itemID] = cached
    return cached
end

function PW.MaxStack(itemID)
    local info = PW.ItemInfo(itemID)
    return info and info.maxStack or 1
end

-- Every occupied slot, as the plain records Sort.lua works with.
function PW.Scan()
    local items = {}
    for bag = PW.FirstBag(), PW.LastBag() do
        for slot = 1, PW.NumSlots(bag) do
            local info = PW.SlotInfo(bag, slot)
            if info then
                local details = PW.ItemInfo(info.itemID)
                items[#items + 1] = {
                    bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink,
                    count = info.stackCount or 1, icon = info.iconFileID, locked = info.isLocked and true or false,
                    quality = info.quality or (details and details.quality), noValue = info.hasNoValue,
                    loaded = details ~= nil,
                    name = details and details.name, classID = details and details.classID,
                    itemLevel = details and details.itemLevel, sellPrice = details and details.sellPrice or 0,
                }
            end
        end
    end
    return items
end

-- Free slots: total, plus the first one in a general-purpose bag.
function PW.FreeSlots()
    local total, firstBag, firstSlot = 0, nil, nil
    for bag = PW.FirstBag(), PW.LastBag() do
        local free, family = getNumFree(bag)
        free = free or 0
        total = total + free
        if free > 0 and not firstBag and (family == 0 or family == nil) then
            for slot = 1, PW.NumSlots(bag) do
                if not PW.SlotInfo(bag, slot) then
                    firstBag, firstSlot = bag, slot
                    break
                end
            end
        end
    end
    return total, firstBag, firstSlot
end

function PW.TotalSlots()
    local total = 0
    for bag = PW.FirstBag(), PW.LastBag() do total = total + PW.NumSlots(bag) end
    return total
end

---------------------------------------------------------------------------
-- Coinwise link
---------------------------------------------------------------------------

function PW.Coinwise()
    local api = CoinwiseAPI
    if type(api) == "table" and (api.version or 0) >= 1 and api.IsReady and api.IsReady() then return api end
    return nil
end

local function addonLoaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
    return IsAddOnLoaded and IsAddOnLoaded(name)
end

-- Coinwise is running but too old to share its decisions (before 0.2.0).
function PW.CoinwiseTooOld()
    return CoinwiseAPI == nil and addonLoaded("Coinwise") and true or false
end

local function decide(item)
    local api = PW.Coinwise()
    if not api then return nil end
    return api.GetSlotDecision(item.bag, item.slot)
end

-- Scans, classifies and sorts the bags. Returns sections and the raw items.
function PW.Build()
    local items = PW.Sort.Classify(PW.Scan(), PackwiseDB.split and decide or nil)
    return PW.Sort.Build(items, PackwiseDB.split), items
end

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------

local defaults = {
    enabled = true,  -- replace the default bags
    split = true,    -- Auction / Vendor / Keep sections
    columns = 10,
    scale = 1,
}

PW.On("ADDON_LOADED", function(_, name)
    if name ~= addonName then return end
    if type(PackwiseDB) ~= "table" then PackwiseDB = {} end
    for key, value in pairs(defaults) do
        if PackwiseDB[key] == nil then PackwiseDB[key] = value end
    end
    PackwiseDB.columns = math.max(8, math.min(20, math.floor(tonumber(PackwiseDB.columns) or 10)))
    PackwiseDB.scale = math.max(0.6, math.min(1.6, tonumber(PackwiseDB.scale) or 1))
    PW.ready = true
end)

PW.On("PLAYER_LOGIN", function()
    if PW.Bag then PW.Bag.Init() end
    if PW.Hooks then PW.Hooks.Install() end
    local api = CoinwiseAPI
    if type(api) == "table" and api.RegisterCallback then
        api.RegisterCallback(function() if PW.Bag then PW.Bag.Dirty() end end)
    end
end)
