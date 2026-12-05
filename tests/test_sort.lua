-- Unit tests for Packwise/Sort.lua. Run from the repository root:
--   lua5.1 tests/test_sort.lua
local PW = {Money = function(copper) return tostring(copper) .. "c" end}
assert(loadfile("Packwise/Sort.lua"))("Packwise", PW)
local Sort = PW.Sort

local failures, count = 0, 0
local function test(name, body)
    count = count + 1
    local ok, problem = pcall(body)
    if ok then print("ok   " .. name) else failures = failures + 1; print("FAIL " .. name .. ": " .. tostring(problem)) end
end
local function eq(actual, expected, what)
    if actual ~= expected then error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2) end
end

local nextSlot = 0
local function item(fields)
    nextSlot = nextSlot + 1
    local made = {bag = 0, slot = nextSlot, count = 1, quality = 1, loaded = true, sellPrice = 0, itemID = nextSlot, classID = 15}
    for key, value in pairs(fields) do made[key] = value end
    return made
end
local function ids(list)
    local out = {}
    for index, entry in ipairs(list) do out[index] = entry.name or tostring(entry.itemID) end
    return table.concat(out, ",")
end

test("fallback vendors gray items with a price and keeps the rest", function()
    local items = Sort.Classify({
        item{name = "gray", quality = 0, sellPrice = 25, count = 4},
        item{name = "grayNoPrice", quality = 0, sellPrice = 0},
        item{name = "white", quality = 1, sellPrice = 100},
        item{name = "grayNoValue", quality = 0, sellPrice = 10, noValue = true},
    })
    eq(items[1].action, "vendor", "gray")
    eq(items[1].value, 100, "gray value is per-item price times stack")
    eq(items[2].action, "keep", "gray without a price")
    eq(items[3].action, "keep", "white")
    eq(items[4].action, "keep", "gray flagged no value")
end)

test("Coinwise decisions win over the fallback", function()
    local items = Sort.Classify({item{name = "a", quality = 0, sellPrice = 5}, item{name = "b"}}, function(entry)
        if entry.name == "a" then return {action = "keep", value = 0, reason = "Your choice: keep", chosen = true} end
        return {action = "auction", value = 5000}
    end)
    eq(items[1].action, "keep"); eq(items[1].chosen, true)
    eq(items[2].action, "auction"); eq(items[2].value, 5000)
end)

test("sections come out Auction, Vendor, Keep and skip empty ones", function()
    local items = Sort.Classify({
        item{name = "k", quality = 1}, item{name = "v", quality = 0, sellPrice = 10},
    })
    local sections = Sort.Build(items, true)
    eq(#sections, 2, "section count")
    eq(sections[1].key, "vendor"); eq(sections[2].key, "keep")
end)

test("auction and vendor sort highest value first, with totals", function()
    local items = Sort.Classify({
        item{name = "cheap", itemID = 1}, item{name = "dear", itemID = 2}, item{name = "mid", itemID = 3},
        item{name = "v1", itemID = 4}, item{name = "v2", itemID = 5},
    }, function(entry)
        local values = {cheap = {"auction", 100}, dear = {"auction", 90000}, mid = {"auction", 2500}, v1 = {"vendor", 40}, v2 = {"vendor", 700}}
        local v = values[entry.name]
        return {action = v[1], value = v[2]}
    end)
    local sections = Sort.Build(items, true)
    eq(ids(sections[1].items), "dear,mid,cheap", "auction order")
    eq(sections[1].total, 92600, "auction total")
    eq(ids(sections[2].items), "v2,v1", "vendor order")
    eq(sections[2].total, 740, "vendor total")
end)

test("equal values keep the same item together, fullest stack first", function()
    local items = Sort.Classify({
        item{name = "x", itemID = 9, count = 3}, item{name = "y", itemID = 7, count = 1},
        item{name = "x", itemID = 9, count = 20},
    }, function() return {action = "vendor", value = 60} end)
    local list = Sort.Build(items, true)[1].items
    eq(list[1].itemID, 7); eq(list[2].count, 20); eq(list[3].count, 3)
end)

test("keep sorts by kind, quality, then name, hearthstone first, unloaded last", function()
    local items = Sort.Classify({
        item{name = "Linen Cloth", classID = 7, quality = 1},
        item{name = "Unknown", loaded = false, classID = nil, name = nil},
        item{name = "Blue Sword", classID = 2, quality = 3},
        item{name = "Green Sword", classID = 2, quality = 2},
        item{name = "Bread", classID = 0},
        item{name = "Apple", classID = 0},
        item{name = "Hearthstone", itemID = 6948, classID = 15},
        item{name = "Quest Thing", classID = 12},
    })
    local list = Sort.Build(items, true)[1].items
    eq(ids(list), "Hearthstone,Quest Thing,Apple,Bread,Blue Sword,Green Sword,Linen Cloth," .. list[#list].itemID, "keep order")
end)

test("split off gives one list sorted by kind", function()
    local items = Sort.Classify({item{name = "b", classID = 0}, item{name = "a", classID = 0, quality = 0, sellPrice = 5}})
    local sections = Sort.Build(items, false)
    eq(#sections, 1); eq(sections[1].key, "all"); eq(ids(sections[1].items), "b,a", "quality before name")
end)

test("empty bags give no sections", function()
    eq(#Sort.Build({}, true), 0); eq(#Sort.Build({}, false), 0)
end)

test("restack moves the smallest partial onto the largest, ignoring full and locked stacks", function()
    local items = {
        item{itemID = 50, count = 20}, item{itemID = 50, count = 5}, item{itemID = 50, count = 12},
        item{itemID = 50, count = 2, locked = true}, item{itemID = 60, count = 1},
    }
    local from, to = Sort.NextRestack(items, function(id) return id == 50 and 20 or 1 end)
    eq(from.count, 5, "from"); eq(to.count, 12, "to")
end)

test("restack does nothing when every stack is full or alone", function()
    local items = {item{itemID = 50, count = 20}, item{itemID = 50, count = 20}, item{itemID = 51, count = 3}}
    local from = Sort.NextRestack(items, function() return 20 end)
    eq(from, nil)
end)

test("restack terminates on a simulated bag", function()
    local items = {}
    for _, c in ipairs({3, 7, 1, 19, 4, 4, 10}) do items[#items + 1] = item{itemID = 77, count = c} end
    local moves = 0
    while true do
        local from, to = Sort.NextRestack(items, function() return 20 end)
        if not from then break end
        moves = moves + 1
        local moved = math.min(from.count, 20 - to.count)
        to.count, from.count = to.count + moved, from.count - moved
        if from.count == 0 then
            for index, entry in ipairs(items) do if entry == from then table.remove(items, index) break end end
        end
        assert(moves < 50, "too many moves")
    end
    local total, partial = 0, 0
    for _, entry in ipairs(items) do total = total + entry.count; if entry.count < 20 then partial = partial + 1 end end
    eq(total, 48, "no items lost"); eq(partial, 1, "one partial stack left")
end)

print(string.format("%d of %d tests passed", count - failures, count))
os.exit(failures == 0 and 0 or 1)
