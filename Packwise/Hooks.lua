local _, PW = ...

-- Opens Packwise wherever the game would open the backpack or a bag:
-- the B key, the backpack and bag buttons, vendors, mailboxes and the bank.
-- Bank bags and the keyring still use the game's own windows.

local Hooks = {}
PW.Hooks = Hooks

local NAMES = {
    "ToggleBackpack", "OpenBackpack", "CloseBackpack",
    "ToggleBag", "OpenBag", "CloseBag",
    "OpenAllBags", "CloseAllBags", "ToggleAllBags",
}
local original = {}
local installed = false

local function active()
    return PackwiseDB and PackwiseDB.enabled and PW.Bag and PW.Bag.Ready()
end

local function ours(bag)
    return bag == nil or (type(bag) == "number" and bag >= PW.FirstBag() and bag <= PW.LastBag())
end

local function call(name, ...)
    if original[name] then return original[name](...) end
end

-- Closes any of the game's own bag windows that are open.
local function closeDefaultBags()
    for bag = PW.FirstBag(), PW.LastBag() do
        if original.CloseBag then pcall(original.CloseBag, bag) end
    end
end

function Hooks.Install()
    if installed then return end
    installed = true
    for _, name in ipairs(NAMES) do original[name] = _G[name] end

    ToggleBackpack = function(...)
        if not active() then return call("ToggleBackpack", ...) end
        PW.Bag.Toggle()
    end
    OpenBackpack = function(...)
        if not active() then return call("OpenBackpack", ...) end
        PW.Bag.Open()
    end
    CloseBackpack = function(...)
        if not active() then return call("CloseBackpack", ...) end
        PW.Bag.Close()
    end
    ToggleBag = function(bag, ...)
        if not active() or not ours(bag) then return call("ToggleBag", bag, ...) end
        PW.Bag.Toggle()
    end
    OpenBag = function(bag, ...)
        if not active() or not ours(bag) then return call("OpenBag", bag, ...) end
        PW.Bag.Open()
    end
    CloseBag = function(bag, ...)
        if not active() or not ours(bag) then return call("CloseBag", bag, ...) end
        PW.Bag.Close()
    end
    -- Vendors, mailboxes and the bank pass themselves in, so the bag only
    -- closes with them when they were the ones that opened it.
    OpenAllBags = function(opener, ...)
        if not active() then return call("OpenAllBags", opener, ...) end
        PW.Bag.Open(opener)
    end
    CloseAllBags = function(closer, ...)
        if not active() then return call("CloseAllBags", closer, ...) end
        PW.Bag.Close(closer)
    end
    ToggleAllBags = function(...)
        if not active() then return call("ToggleAllBags", ...) end
        PW.Bag.Toggle()
    end

    if active() then closeDefaultBags() end
end

-- Switching back to the game's bags (or to Packwise) takes effect at once.
function Hooks.Changed()
    if not installed then return end
    if active() then
        closeDefaultBags()
    elseif PW.Bag then
        PW.Bag.Close()
    end
end
