-- Loads Packwise (and Coinwise, when a checkout is given) into a minimal fake
-- WoW client, opens the bag and checks what it draws. Run from the repo root:
--   lua5.1 tests/smoke.lua [path/to/Coinwise/Coinwise]
local coinwisePath = arg[1]

---------------------------------------------------------------------------
-- Fake client
---------------------------------------------------------------------------

local timers = {}
C_Timer = {After = function(_, fn) timers[#timers + 1] = fn end}
local function flush()
    for _ = 1, 20 do
        if #timers == 0 then return end
        local run = timers
        timers = {}
        for _, fn in ipairs(run) do fn() end
    end
end

local now = 1765000000
time = function() return now end
date = os.date
GetRealmName = function() return "Test" end
UnitFactionGroup = function() return "Horde" end
GetMoney = function() return 123456 end
InCombatLockdown = function() return false end
IsAltKeyDown = function() return false end
IsModifiedClick = function() return false end
PlaySound = function() end
SOUNDKIT = {IG_BACKPACK_OPEN = 1, IG_BACKPACK_CLOSE = 2}
UISpecialFrames = {}
tinsert = table.insert
SlashCmdList = {}
NUM_BAG_SLOTS = 4
ITEM_QUALITY_COLORS = {}
for q = 0, 7 do ITEM_QUALITY_COLORS[q] = {r = 1, g = 1, b = 1} end
geterrorhandler = function() return function(message) error(message) end end
local printed = {}
print = function(...) printed[#printed + 1] = table.concat({...}, " ") end
strsplit = function(sep, text) local out = {} for part in text:gmatch("[^" .. sep .. "]+") do out[#out + 1] = part end return unpack(out) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
hooksecurefunc = function() end

-- Items: id -> name, quality, ilvl, maxStack, sellPrice, classID
local ITEMS = {
    [6948] = {"Hearthstone", 1, 1, 1, 0, 15},
    [2589] = {"Linen Cloth", 1, 5, 20, 13, 7},
    [4306] = {"Silk Cloth", 1, 20, 20, 150, 7},
    [3300] = {"Rabbit's Foot", 0, 1, 10, 4, 15},
    [4865] = {"Ruined Pelt", 0, 1, 10, 5, 15},
    [2287] = {"Haunch of Meat", 1, 15, 20, 6, 0},
    [15330] = {"Green Blade", 2, 30, 1, 1200, 2},
}
GetItemInfo = function(id)
    local i = ITEMS[id]
    if not i then return nil end
    return i[1], "|Hitem:" .. id .. "|h[" .. i[1] .. "]|h", i[2], i[3], 1, "", "", i[4], "", 134400 + id, i[5], i[6], 0, 0
end

-- bag -> slot -> {itemID, count}
local bags = {
    [0] = {size = 16, [1] = {6948, 1}, [2] = {2589, 7}, [3] = {3300, 3}, [5] = {2589, 12}, [6] = {4306, 20}},
    [1] = {size = 10, [1] = {4865, 2}, [2] = {2287, 5}, [4] = {15330, 1}, [7] = {4306, 4}},
}
local cursor, locks = nil, {}
local function bag(b) return bags[b] or {size = 0} end
C_Container = {
    GetContainerNumSlots = function(b) return bag(b).size end,
    GetContainerNumFreeSlots = function(b)
        local free = 0
        for s = 1, bag(b).size do if not bag(b)[s] then free = free + 1 end end
        return free, 0
    end,
    GetContainerItemInfo = function(b, s)
        local e = bag(b)[s]
        if not e then return nil end
        local i = ITEMS[e[1]]
        return {itemID = e[1], stackCount = e[2], iconFileID = 134400 + e[1], quality = i[2], isLocked = locks[b * 100 + s] or false,
            hyperlink = "|Hitem:" .. e[1] .. "|h[" .. i[1] .. "]|h", hasNoValue = i[5] == 0, isBound = false}
    end,
    GetContainerItemCooldown = function() return 0, 0, 1 end,
    PickupContainerItem = function(b, s)
        local here = bag(b)[s]
        if not cursor then
            if here then cursor = {b, s} end
            return
        end
        local from = bag(cursor[1])[cursor[2]]
        if here and here[1] == from[1] then
            local max = ITEMS[here[1]][4]
            local moved = math.min(from[2], max - here[2])
            here[2], from[2] = here[2] + moved, from[2] - moved
            if from[2] == 0 then bag(cursor[1])[cursor[2]] = nil end
        elseif not here then
            bag(b)[s], bag(cursor[1])[cursor[2]] = from, nil
        end
        cursor = nil
    end,
    UseContainerItem = function() end,
}
CursorHasItem = function() return cursor ~= nil end
ClearCursor = function() cursor = nil end

-- Widgets: every unknown method is a no-op.
local frames = {}
local Widget = {}
local FIELDS = {IconBorder = true, NewItemTexture = true, BattlepayItemTexture = true, JunkIcon = true,
    Cooldown = true, UpdateTooltip = true, Icon = true, Count = true}
Widget.__index = function(self, key)
    local method = rawget(Widget, key)
    if method then return method end
    -- Fields (lowercase, or known child names) are simply missing; methods are no-ops.
    if FIELDS[key] or key:match("^%l") then return nil end
    return function() end
end
local function widget(kind, name, parent)
    local w = setmetatable({kind = kind, name = name, parent = parent, scripts = {}, shown = kind ~= "Frame" or true, id = 0, points = {}}, Widget)
    if name then _G[name] = w; frames[name] = w end
    return w
end
function Widget:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function Widget:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown end
function Widget:SetScript(event, fn) self.scripts[event] = fn end
function Widget:GetScript(event) return self.scripts[event] end
function Widget:HookScript(event, fn)
    local old = self.scripts[event]
    self.scripts[event] = function(...) if old then old(...) end fn(...) end
end
function Widget:SetID(id) self.id = id end
function Widget:GetID() return self.id end
function Widget:GetParent() return self.parent end
function Widget:GetName() return self.name end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:SetPoint(...) self.points[#self.points + 1] = {...} end
function Widget:ClearAllPoints() self.points = {} end
function Widget:SetSize(w, h) self.w, self.h = w, h end
function Widget:SetWidth(w) self.w = w end
function Widget:SetHeight(h) self.h = h end
function Widget:GetWidth() return self.w or 1024 end
function Widget:GetHeight() return self.h or 768 end
function Widget:GetSize() return self:GetWidth(), self:GetHeight() end
function Widget:GetCenter() return 500, 400 end
function Widget:GetTop() return 600 end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:SetDesaturated(v) self.desaturated = v end
function Widget:SetTexture(t) self.texture = t end
function Widget:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
function Widget:IsOwned() return false end
function Widget:NumLines() return 0 end
function Widget:CreateTexture() return widget("Texture", nil, self) end
function Widget:CreateFontString() return widget("FontString", nil, self) end
function Widget:CreateMaskTexture() return widget("Texture", nil, self) end
function Widget:SetNormalFontObject() end

local eventFrames = {}
CreateFrame = function(kind, name, parent, template)
    local w = widget(kind, name, parent)
    w.shown = true
    if template == "ContainerFrameItemButtonTemplate" then
        w.template = true
        w.icon = widget("Texture", name and name .. "IconTexture", w)
        w.Count = widget("FontString", name and name .. "Count", w)
        w.scripts.OnClick = function(self, button)
            C_Container.PickupContainerItem(self:GetParent():GetID(), self:GetID())
        end
    end
    eventFrames[#eventFrames + 1] = w
    return w
end
UIParent = widget("Frame", "UIParent")
Minimap = widget("Frame", "Minimap")
WorldFrame = widget("Frame", "WorldFrame")
GameTooltip = widget("GameTooltip", "GameTooltip")
GameFontHighlightSmall, GameFontDisableSmall, GameFontNormal = {}, {}, {}
BackdropTemplateMixin = {}
SetItemButtonTexture = function(b, t) b.icon:SetTexture(t) end
SetItemButtonCount = function(b, c) b.Count:SetText(c) end
SetItemButtonDesaturated = function(b, v) b.icon:SetDesaturated(v) end
CooldownFrame_Set = function() end

-- Default bag functions, so we can see whether Packwise replaced them.
local defaultCalls = {}
for _, name in ipairs({"ToggleBackpack", "OpenBackpack", "CloseBackpack", "ToggleBag", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags", "ToggleAllBags"}) do
    _G[name] = function() defaultCalls[#defaultCalls + 1] = name end
end

local function fire(event, ...)
    for _, w in ipairs(eventFrames) do
        if w.events and w.events[event] and w.scripts.OnEvent then w.scripts.OnEvent(w, event, ...) end
    end
end

local function loadAddon(dir, name)
    local ns = {}
    local toc = assert(io.open(dir .. "/" .. name .. ".toc")):read("*a")
    for line in toc:gmatch("[^\r\n]+") do
        if not line:match("^#") and line:match("%.lua$") then
            assert(loadfile(dir .. "/" .. line))(name, ns)
        end
    end
    return ns
end

---------------------------------------------------------------------------
-- Checks
---------------------------------------------------------------------------

local failures = 0
local function check(name, ok, detail)
    io.write((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ("  " .. tostring(detail or ""))) .. "\n")
    if not ok then failures = failures + 1 end
end

local CW
if coinwisePath then CW = loadAddon(coinwisePath, "Coinwise") end
local PW = loadAddon("Packwise", "Packwise")
if coinwisePath then fire("ADDON_LOADED", "Coinwise") end
fire("ADDON_LOADED", "Packwise")
fire("PLAYER_LOGIN")
flush()

check("bag window exists", PackwiseFrame ~= nil)
ToggleBackpack()
flush()
check("B key opens Packwise", PackwiseFrame:IsShown())
check("default bags not opened", #defaultCalls == 0 or (function() for _, c in ipairs(defaultCalls) do if c ~= "CloseBag" then return false end end return true end)(), table.concat(defaultCalls, ","))

local sections = PW.Build()
local names = {}
for _, section in ipairs(sections) do
    local list = {}
    for _, item in ipairs(section.items) do list[#list + 1] = item.name .. "x" .. item.count end
    names[#names + 1] = section.key .. ": " .. table.concat(list, ", ")
end
io.write("     " .. table.concat(names, "\n     ") .. "\n")

if coinwisePath then
    check("CoinwiseAPI is published", type(CoinwiseAPI) == "table" and CoinwiseAPI.version == 1)
    -- Give Coinwise auction prices for silk (well above vendor) and a fresh check.
    for day = 0, 3 do
        now = 1765000000 - day * 86400
        CW.RecordPrice(4306, 2000, 5)
    end
    now = 1765000000
    CW.RecordPrice(4306, 2000, 5)
    CoinwiseDB.settings.minProfit = 100
    flush()
    sections = PW.Build()
    check("auction section comes first", sections[1] and sections[1].key == "auction", sections[1] and sections[1].key)
    local auction = sections[1].items
    check("silk stacks are in auction", #auction == 2 and auction[1].itemID == 4306, #auction)
    check("bigger silk stack first (worth more)", auction[1].count == 20 and auction[1].value > auction[2].value)
    local d = CoinwiseAPI.GetSlotDecision(0, 6)
    check("API value is this slot's stack", d and d.action == "auction" and d.value == d.auctionEach * 20, d and d.value)
    local vendor
    for _, s in ipairs(sections) do if s.key == "vendor" then vendor = s end end
    check("grays are in vendor, highest first", vendor and vendor.items[1].itemID == 3300 and vendor.items[1].value == 12, vendor and vendor.items[1].name)
    -- Hand choice through the API.
    CoinwiseAPI.SetItemChoice(4306, "keep")
    flush()
    sections = PW.Build()
    check("SetItemChoice moves silk to keep", sections[1].key ~= "auction", sections[1].key)
    CoinwiseAPI.SetItemChoice(4306, nil)
    flush()
    -- The bag redraws when Coinwise changes its mind.
    local before = PackwiseFrame.slots.text
    check("bag shows free slots", before == "17 / 26 free", before)
else
    sections = PW.Build()
    check("without Coinwise, grays go to vendor", sections[1].key == "vendor" and #sections[1].items == 2)
    check("without Coinwise, hearthstone heads keep", sections[2].items[1].itemID == 6948)
    check("note suggests installing Coinwise", (PackwiseFrame.note.text or ""):find("Install Coinwise") ~= nil, PackwiseFrame.note.text)
end

-- Clicking a drawn button goes to the slot it shows, not its position.
local button = PackwiseItem0_6
check("button for bag 0 slot 6 exists and is shown", button and button:IsShown())
button.scripts.OnClick(button, "LeftButton")
check("click picks up that slot", cursor and cursor[1] == 0 and cursor[2] == 6)
ClearCursor()

-- Restack: linen 7 + 12 -> 19 in one stack, silk 20 + 4 stays.
PW.Restack.Start()
flush()
local linenStacks = 0
for b = 0, 1 do for s = 1, bag(b).size do local e = bag(b)[s]; if e and e[1] == 2589 then linenStacks = linenStacks + 1 end end end
check("restack merged linen into one stack", linenStacks == 1, linenStacks)

-- Vendor opens and closes the bag only when it opened it.
CloseAllBags()
check("CloseAllBags closes", not PackwiseFrame:IsShown())
local merchant = {}
OpenAllBags(merchant)
check("vendor opens bag", PackwiseFrame:IsShown())
CloseAllBags(merchant)
check("vendor closing closes bag it opened", not PackwiseFrame:IsShown())
ToggleBackpack()
CloseAllBags(merchant)
check("vendor closing leaves a bag you opened", PackwiseFrame:IsShown())

-- Bank bags still go to the game.
defaultCalls = {}
ToggleBag(6)
check("bank bag uses the game's window", defaultCalls[1] == "ToggleBag", defaultCalls[1])

-- Turning Packwise off hands bags back.
SlashCmdList.PACKWISE("off")
defaultCalls = {}
ToggleBackpack()
check("/pack off uses default bags", defaultCalls[1] == "ToggleBackpack" and not PackwiseFrame:IsShown())
SlashCmdList.PACKWISE("on")
SlashCmdList.PACKWISE("columns 4")
check("columns clamp to 8", PackwiseDB.columns == 8)
SlashCmdList.PACKWISE("help")

print = io.write
io.write(string.format("%s\n", failures == 0 and "all smoke checks passed" or (failures .. " smoke checks failed")))
os.exit(failures == 0 and 0 or 1)
