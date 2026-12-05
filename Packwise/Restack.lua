local _, PW = ...

-- Merges partial stacks of the same item, one move at a time, waiting for the
-- server to confirm each move before the next.

local Restack = {}
PW.Restack = Restack

local MAX_MOVES, MAX_WAITS, STEP = 300, 60, 0.12
local running, moves, waits = false, 0, 0

local function finish(message)
    running = false
    if message then PW.Say(message) end
    if PW.Bag then PW.Bag.Dirty() end
end

local function step()
    if not running then return end
    if InCombatLockdown and InCombatLockdown() then return finish("Restacking stopped for combat.") end
    if CursorHasItem and CursorHasItem() then return finish("Restacking stopped: you're holding an item.") end

    local items = PW.Scan()
    for _, item in ipairs(items) do
        if item.locked then
            waits = waits + 1
            if waits > MAX_WAITS then return finish("Restacking stopped: the server stopped answering.") end
            return C_Timer.After(STEP, step)
        end
    end
    waits = 0

    local from, to = PW.Sort.NextRestack(items, PW.MaxStack)
    if not from then return finish(moves > 0 and "Stacks merged." or "Nothing to merge.") end
    moves = moves + 1
    if moves > MAX_MOVES then return finish("Restacking stopped after " .. MAX_MOVES .. " moves.") end

    PW.Pickup(from.bag, from.slot)
    PW.Pickup(to.bag, to.slot)
    if CursorHasItem and CursorHasItem() then ClearCursor() end
    C_Timer.After(STEP, step)
end

function Restack.Start()
    if running then return end
    if InCombatLockdown and InCombatLockdown() then return PW.Say("You can restack after combat.") end
    if CursorHasItem and CursorHasItem() then return PW.Say("Put down the item you're holding first.") end
    running, moves, waits = true, 0, 0
    step()
end

function Restack.Running()
    return running
end
