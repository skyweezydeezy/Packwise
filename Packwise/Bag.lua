local _, PW = ...

-- The one big bag window.

local Bag = {}
PW.Bag = Bag

local SIZE, GAP, PAD = 37, 4, 12
local TOP, HEADER = 64, 20
local ACCENT = {0.73, 0.55, 1.00}
local SECTION_COLOR = {
    auction = {0.38, 0.94, 0.84},
    vendor = {0.95, 0.76, 0.30},
    keep = {0.62, 0.64, 0.68},
    all = {0.62, 0.64, 0.68},
}
local ACTION_LABEL = {auction = "Auction", vendor = "Vendor", keep = "Keep"}

local frame, content, searchBox, freeButton, splitButton, coinwiseButton, restackButton
local holders, buttons, headers = {}, {}, {}
local dirty, queued = true, false
local openedBy = nil
local searchText = ""
local buttonType, useTemplate

local Container = C_Container or {}
local getCooldown = Container.GetContainerItemCooldown or GetContainerItemCooldown

---------------------------------------------------------------------------
-- Small widgets
---------------------------------------------------------------------------

local function label(parent, font, value)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetJustifyH("LEFT")
    text:SetText(value or "")
    return text
end

local function textButton(parent, width, title, onClick)
    local control = CreateFrame("Button", nil, parent)
    control:SetSize(width, 20)
    local background = control:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.14, 0.11, 0.18, 1)
    control:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2", "ADD")
    control:SetNormalFontObject(GameFontHighlightSmall)
    control:SetText(title)
    control:RegisterForClicks("LeftButtonUp")
    control:SetScript("OnClick", onClick)
    return control
end

local function simpleTooltip(owner, title, body)
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(title, 1, 0.82, 0)
        GameTooltip:AddLine(type(body) == "function" and body() or body, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
end

---------------------------------------------------------------------------
-- Item buttons
---------------------------------------------------------------------------

-- The game's own bag-slot template gives right-click to use or sell,
-- shift-click to link, drag and drop, and the normal tooltip. Each button's
-- parent carries the bag number, which is how the template finds its slot.
local function detectTemplate()
    if useTemplate ~= nil then return end
    useTemplate, buttonType = true, "Button"
    if C_XMLUtil and C_XMLUtil.GetTemplateInfo then
        local info = C_XMLUtil.GetTemplateInfo("ContainerFrameItemButtonTemplate")
        if not info then
            useTemplate = false
        elseif info.type then
            buttonType = info.type
        end
    end
end

local function holder(bag)
    local found = holders[bag]
    if not found then
        found = CreateFrame("Frame", "PackwiseBag" .. bag, content)
        found:SetID(bag)
        found:SetAllPoints(content)
        holders[bag] = found
    end
    return found
end

local function addDecisionLines(self)
    local item = self.item
    if not item or not GameTooltip:IsOwned(self) then return end
    local color = SECTION_COLOR[item.action] or SECTION_COLOR.keep
    local text = "Packwise: " .. (ACTION_LABEL[item.action] or "Keep")
    if item.value and item.value > 0 then text = text .. "  " .. PW.Money(item.value) end
    GameTooltip:AddLine(text, color[1], color[2], color[3])
    if item.reason then GameTooltip:AddLine(item.reason, 0.8, 0.8, 0.8, true) end
    if PW.Coinwise() then GameTooltip:AddLine("Alt-click to change what Coinwise does with it.", 0.5, 0.5, 0.5, true) end
    GameTooltip:Show()
end

-- The game refreshes an item tooltip every so often through UpdateTooltip,
-- which would wipe the lines above, so they're added again after each refresh.
local function onEnter(self)
    addDecisionLines(self)
    local current = self.UpdateTooltip
    if current and current ~= self.pwUpdate then
        self.pwInner = current
        self.pwUpdate = self.pwUpdate or function(button, ...)
            if button.pwInner then button.pwInner(button, ...) end
            addDecisionLines(button)
        end
        self.UpdateTooltip = self.pwUpdate
    end
end

-- Alt-click cycles Coinwise's choice for the item, like clicking its tag in Coinwise.
local NEXT_CHOICE = {keep = "vendor", vendor = "auction", auction = "keep"}
local function altClick(self, mouseButton)
    local api = PW.Coinwise()
    if not api or not self.item then return false end
    if mouseButton == "RightButton" then
        api.SetItemChoice(self.item.itemID, nil)
    else
        api.SetItemChoice(self.item.itemID, NEXT_CHOICE[self.item.action] or "keep")
    end
    return true
end

local function plainButton(name, parent)
    local button = CreateFrame("Button", name, parent)
    button.icon = button:CreateTexture(nil, "BORDER")
    button.icon:SetAllPoints()
    button.Count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.Count:SetPoint("BOTTOMRIGHT", -2, 2)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local function bagSlot(self) return self:GetParent():GetID(), self:GetID() end
    button:SetScript("OnClick", function(self, mouseButton)
        local bag, slot = bagSlot(self)
        if IsModifiedClick and IsModifiedClick("CHATLINK") and self.item and self.item.link then
            ChatEdit_InsertLink(self.item.link)
        elseif mouseButton == "RightButton" then
            (Container.UseContainerItem or UseContainerItem)(bag, slot)
        else
            PW.Pickup(bag, slot)
        end
    end)
    button:SetScript("OnDragStart", function(self) PW.Pickup(bagSlot(self)) end)
    button:SetScript("OnReceiveDrag", function(self) PW.Pickup(bagSlot(self)) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(bagSlot(self))
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

local function createButton(bag, slot)
    detectTemplate()
    local parent = holder(bag)
    local name = "PackwiseItem" .. bag .. "_" .. slot
    local button
    if useTemplate then
        local ok, made = pcall(CreateFrame, buttonType, name, parent, "ContainerFrameItemButtonTemplate")
        if ok and made then button = made else useTemplate = false end
    end
    if not button then button = plainButton(name, parent) end
    button:SetID(slot)
    button:SetSize(SIZE, SIZE)

    -- Quality border, unless the template already draws one.
    if not button.IconBorder then
        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        border:SetBlendMode("ADD")
        border:SetPoint("CENTER")
        border:SetSize(SIZE * 1.8, SIZE * 1.8)
        button.pwBorder = border
    end
    -- Thin bar along the bottom in the section's colour, so a dragged or
    -- searched item still shows where it belongs.
    local strip = button:CreateTexture(nil, "OVERLAY", nil, 2)
    strip:SetPoint("BOTTOMLEFT", 2, 2)
    strip:SetPoint("BOTTOMRIGHT", -2, 2)
    strip:SetHeight(2)
    button.pwStrip = strip

    button:HookScript("OnEnter", onEnter)
    -- Alt-click is taken before the template's own click handling.
    local original = button:GetScript("OnClick")
    button:SetScript("OnClick", function(self, mouseButton, ...)
        if IsAltKeyDown() and altClick(self, mouseButton) then return end
        if original then return original(self, mouseButton, ...) end
    end)

    buttons[bag] = buttons[bag] or {}
    buttons[bag][slot] = button
    return button
end

local function getButton(bag, slot)
    return buttons[bag] and buttons[bag][slot] or createButton(bag, slot)
end

local function setTexture(button, texture)
    if SetItemButtonTexture and useTemplate then
        SetItemButtonTexture(button, texture)
    else
        (button.icon or button.Icon):SetTexture(texture)
    end
end

local function setCount(button, count)
    if SetItemButtonCount and useTemplate then
        SetItemButtonCount(button, count)
    else
        button.Count:SetText(count and count > 1 and count or "")
    end
end

local function setDesaturated(button, flag)
    if SetItemButtonDesaturated and useTemplate then
        SetItemButtonDesaturated(button, flag)
    else
        (button.icon or button.Icon):SetDesaturated(flag)
    end
end

local function setQuality(button, item)
    local quality = item.quality
    if button.IconBorder then
        if SetItemButtonQuality then
            SetItemButtonQuality(button, quality, item.link)
        elseif quality and quality > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
            local color = ITEM_QUALITY_COLORS[quality]
            button.IconBorder:SetVertexColor(color.r, color.g, color.b)
            button.IconBorder:Show()
        else
            button.IconBorder:Hide()
        end
    elseif button.pwBorder then
        local color = quality and quality > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if color then
            button.pwBorder:SetVertexColor(color.r, color.g, color.b, 0.8)
            button.pwBorder:Show()
        else
            button.pwBorder:Hide()
        end
    end
end

local function setCooldown(button, bag, slot)
    local cooldown = button.Cooldown or _G[button:GetName() .. "Cooldown"]
    if not cooldown or not getCooldown or not CooldownFrame_Set then return end
    local start, duration, enable = getCooldown(bag, slot)
    CooldownFrame_Set(cooldown, start or 0, duration or 0, enable)
end

local function matches(item)
    if searchText == "" then return true end
    local name = item.name and item.name:lower()
    return name ~= nil and name:find(searchText, 1, true) ~= nil
end

local function drawButton(button, item)
    button.item = item
    setTexture(button, item.icon)
    setCount(button, item.count)
    setDesaturated(button, item.locked)
    setQuality(button, item)
    setCooldown(button, item.bag, item.slot)
    local color = SECTION_COLOR[item.action] or SECTION_COLOR.keep
    button.pwStrip:SetColorTexture(color[1], color[2], color[3], PackwiseDB.split and 0.9 or 0)
    button:SetAlpha(matches(item) and 1 or 0.25)
    if button.NewItemTexture then button.NewItemTexture:Hide() end
    if button.BattlepayItemTexture then button.BattlepayItemTexture:Hide() end
    if button.JunkIcon then button.JunkIcon:SetShown(item.quality == 0 and (item.sellPrice or 0) > 0) end
    button:Show()
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------

local function header(index)
    local found = headers[index]
    if not found then
        found = CreateFrame("Frame", nil, content)
        found:SetHeight(HEADER)
        found.title = label(found, "GameFontNormalSmall")
        found.title:SetPoint("LEFT", 0, 0)
        found.total = label(found, "GameFontHighlightSmall")
        found.total:SetPoint("RIGHT", 0, 0)
        found.total:SetJustifyH("RIGHT")
        found.line = found:CreateTexture(nil, "ARTWORK")
        found.line:SetPoint("BOTTOMLEFT", 0, 1)
        found.line:SetPoint("BOTTOMRIGHT", 0, 1)
        found.line:SetHeight(1)
        headers[index] = found
    end
    return found
end

local function plural(count, word)
    return count .. " " .. word .. (count == 1 and "" or "s")
end

local function width()
    local columns = PackwiseDB.columns
    return columns * SIZE + (columns - 1) * GAP
end

function Bag.Layout()
    if not frame then return end
    dirty = false
    local sections = PW.Build()
    local columns = PackwiseDB.columns
    local inner = width()

    for _, list in pairs(buttons) do
        for _, button in pairs(list) do
            button:Hide()
            button.item = nil
        end
    end
    for _, found in ipairs(headers) do found:Hide() end

    local y, column = 0, 0
    local function place(control)
        if column == columns then
            column = 0
            y = y + SIZE + GAP
        end
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", content, "TOPLEFT", column * (SIZE + GAP), -y)
        column = column + 1
    end

    for index, section in ipairs(sections) do
        if index > 1 then y = y + SIZE + GAP + 6 end
        local top = header(index)
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        top:SetWidth(inner)
        local color = SECTION_COLOR[section.key] or SECTION_COLOR.keep
        top.title:SetText(section.label:upper() .. "  |cff8a8a8a" .. plural(#section.items, "slot") .. "|r")
        top.title:SetTextColor(color[1], color[2], color[3])
        top.total:SetText(section.total > 0 and ((section.key == "auction" and "about " or "") .. PW.Money(section.total)) or "")
        top.line:SetColorTexture(color[1], color[2], color[3], 0.35)
        top:Show()
        y = y + HEADER + 4
        column = 0
        for _, item in ipairs(section.items) do
            local button = getButton(item.bag, item.slot)
            drawButton(button, item)
            place(button)
        end
    end

    -- One cell for every empty slot: drop an item on it to put it in the first free slot.
    local free = PW.FreeSlots()
    if #sections == 0 then column = 0 end
    place(freeButton)
    freeButton.count:SetText(free)
    freeButton:Show()
    y = y + SIZE

    content:SetSize(inner, math.max(y, SIZE))
    frame:SetSize(inner + PAD * 2, TOP + y + 40)
    frame.slots:SetText(string.format("%d / %d free", free, PW.TotalSlots()))
    Bag.DrawMoney()

    local api = PW.Coinwise()
    coinwiseButton:SetShown(api ~= nil)
    splitButton:SetText(PackwiseDB.split and "Sections" or "One list")
    if PackwiseDB.split and not api then
        frame.note:SetText(PW.CoinwiseTooOld() and "Update Coinwise to 0.2.0 or newer for auction prices."
            or "Install Coinwise to sort auction and vendor items by price.")
        frame.note:Show()
    else
        frame.note:Hide()
    end
end

-- Locks and cooldowns change often; redraw them without re-sorting.
function Bag.UpdateSlots()
    if not frame or not frame:IsShown() then return end
    for bag, list in pairs(buttons) do
        for slot, button in pairs(list) do
            if button.item and button:IsShown() then
                local info = PW.SlotInfo(bag, slot)
                setDesaturated(button, info and info.isLocked or false)
                setCooldown(button, bag, slot)
            end
        end
    end
end

function Bag.DrawMoney()
    if frame and GetMoney then frame.money:SetText(PW.Money(GetMoney())) end
end

function Bag.Dirty()
    dirty = true
    if not frame or not frame:IsShown() or queued then return end
    queued = true
    C_Timer.After(0.05, function()
        queued = false
        if frame:IsShown() and dirty then Bag.Layout() end
    end)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function savePosition()
    local x, y = frame:GetCenter()
    local w, h = UIParent:GetSize()
    if x and y and w > 0 and h > 0 then PackwiseDB.window = {x = x / w, top = frame:GetTop() / h} end
end

local function restorePosition()
    frame:ClearAllPoints()
    local position = PackwiseDB.window
    if type(position) == "table" and type(position.x) == "number" and type(position.top) == "number"
        and position.x >= 0 and position.x <= 1 and position.top >= 0 and position.top <= 1 then
        frame:SetPoint("TOP", UIParent, "BOTTOMLEFT", position.x * UIParent:GetWidth(), position.top * UIParent:GetHeight())
    else
        frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 110)
    end
end

local function createFreeButton()
    freeButton = CreateFrame("Button", "PackwiseFreeSlots", content)
    freeButton:SetSize(SIZE, SIZE)
    local art = freeButton:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
    freeButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    freeButton.count = label(freeButton, "NumberFontNormal")
    freeButton.count:SetPoint("BOTTOMRIGHT", -3, 3)
    local function drop()
        if not CursorHasItem() then return end
        local _, bag, slot = PW.FreeSlots()
        if bag then PW.Pickup(bag, slot) else PW.Say("Your bags are full.") end
    end
    freeButton:RegisterForClicks("LeftButtonUp")
    freeButton:SetScript("OnClick", drop)
    freeButton:SetScript("OnReceiveDrag", drop)
    simpleTooltip(freeButton, "Empty slots", "Drop an item here to put it in the first free slot.")
end

local function createWindow()
    frame = CreateFrame("Frame", "PackwiseFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetBackdrop({bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1})
    frame:SetBackdropColor(0.06, 0.05, 0.08, 0.96)
    frame:SetBackdropBorderColor(ACCENT[1] * 0.6, ACCENT[2] * 0.6, ACCENT[3] * 0.6, 1)
    frame:SetScale(PackwiseDB.scale)
    frame:Hide()
    tinsert(UISpecialFrames, "PackwiseFrame")
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    frame:SetScript("OnShow", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN then PlaySound(SOUNDKIT.IG_BACKPACK_OPEN) end
        Bag.Layout()
    end)
    frame:SetScript("OnHide", function()
        openedBy = nil
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_BACKPACK_CLOSE then PlaySound(SOUNDKIT.IG_BACKPACK_CLOSE) end
        if searchBox then searchBox:ClearFocus() end
    end)

    local title = label(frame, "GameFontNormalLarge", "PACKWISE")
    title:SetPoint("TOPLEFT", PAD, -10)
    title:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])

    local close = textButton(frame, 20, "X", function() frame:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)
    restackButton = textButton(frame, 58, "Restack", function() PW.Restack.Start() end)
    restackButton:SetPoint("RIGHT", close, "LEFT", -4, 0)
    simpleTooltip(restackButton, "Restack", "Merge partial stacks of the same item to free up slots.")
    splitButton = textButton(frame, 64, "Sections", function()
        PackwiseDB.split = not PackwiseDB.split
        Bag.Layout()
    end)
    splitButton:SetPoint("RIGHT", restackButton, "LEFT", -4, 0)
    simpleTooltip(splitButton, "Layout", "Switch between Auction / Vendor / Keep sections and one list sorted by kind.")
    coinwiseButton = textButton(frame, 64, "Coinwise", function()
        local api = PW.Coinwise()
        if api then api.Toggle() end
    end)
    coinwiseButton:SetPoint("RIGHT", splitButton, "LEFT", -4, 0)
    simpleTooltip(coinwiseButton, "Coinwise", "Open Coinwise to change settings or sell.")

    searchBox = CreateFrame("EditBox", "PackwiseSearch", frame, "InputBoxTemplate")
    searchBox:SetPoint("TOPLEFT", PAD + 6, -36)
    searchBox:SetPoint("TOPRIGHT", -PAD, -36)
    searchBox:SetHeight(20)
    searchBox:SetAutoFocus(false)
    searchBox.placeholder = label(searchBox, "GameFontDisableSmall", "Search")
    searchBox.placeholder:SetPoint("LEFT", 2, 0)
    searchBox:SetScript("OnTextChanged", function(self)
        searchText = (self:GetText() or ""):lower()
        self.placeholder:SetShown(searchText == "")
        Bag.Layout()
    end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", PAD, -TOP)

    frame.money = label(frame, "GameFontHighlightSmall")
    frame.money:SetPoint("BOTTOMLEFT", PAD, 12)
    frame.slots = label(frame, "GameFontHighlightSmall")
    frame.slots:SetPoint("BOTTOMRIGHT", -PAD, 12)
    frame.slots:SetJustifyH("RIGHT")
    frame.note = label(frame, "GameFontDisableSmall")
    frame.note:SetPoint("BOTTOMLEFT", PAD, 26)
    frame.note:SetPoint("BOTTOMRIGHT", -PAD, 26)

    createFreeButton()
    restorePosition()
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

function Bag.Init()
    if frame then return end
    createWindow()
end

function Bag.Ready()
    return frame ~= nil
end

function Bag.Open(opener)
    if not frame then return end
    if not frame:IsShown() then
        openedBy = opener
        frame:Show()
    end
end

-- A vendor, mailbox or bank closing only closes the bag if it opened it.
function Bag.Close(closer)
    if not frame or not frame:IsShown() then return end
    if closer ~= nil and openedBy ~= closer then return end
    frame:Hide()
end

function Bag.Toggle()
    if not frame then return end
    if frame:IsShown() then frame:Hide() else Bag.Open() end
end

function Bag.ApplySettings()
    if not frame then return end
    frame:SetScale(PackwiseDB.scale)
    if frame:IsShown() then Bag.Layout() end
end

function Bag.ResetPosition()
    PackwiseDB.window = nil
    if frame then restorePosition() end
end

PW.On("BAG_UPDATE_DELAYED", Bag.Dirty)
PW.On("GET_ITEM_INFO_RECEIVED", Bag.Dirty)
PW.On("PLAYER_MONEY", function() Bag.DrawMoney() end)
PW.On("ITEM_LOCK_CHANGED", function() Bag.UpdateSlots() end)
PW.On("BAG_UPDATE_COOLDOWN", function() Bag.UpdateSlots() end)

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

local HELP = {
    "/pack  open or close the bag",
    "/pack restack  merge partial stacks",
    "/pack split  switch between sections and one list",
    "/pack columns 8-20  slots per row (now %d)",
    "/pack scale 0.6-1.6  window size (now %.2f)",
    "/pack off  go back to the game's own bags (/pack on to return)",
    "/pack reset  move the window back",
}

SLASH_PACKWISE1 = "/packwise"
SLASH_PACKWISE2 = "/pack"
SlashCmdList.PACKWISE = function(message)
    local command, argument = (message or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local number = tonumber(argument)
    if command == "" then
        if PackwiseDB.enabled then Bag.Toggle() else PW.Say("Packwise is off. Type /pack on to use it.") end
    elseif command == "restack" then
        PW.Restack.Start()
    elseif command == "split" then
        PackwiseDB.split = not PackwiseDB.split
        Bag.ApplySettings()
        PW.Say(PackwiseDB.split and "Showing Auction, Vendor and Keep sections." or "Showing one list sorted by kind.")
    elseif (command == "columns" or command == "cols") and number then
        PackwiseDB.columns = math.max(8, math.min(20, math.floor(number)))
        Bag.ApplySettings()
        PW.Say("Showing " .. PackwiseDB.columns .. " slots per row.")
    elseif command == "scale" and number then
        PackwiseDB.scale = math.max(0.6, math.min(1.6, number))
        Bag.ApplySettings()
    elseif command == "off" or command == "on" then
        PackwiseDB.enabled = command == "on"
        if PW.Hooks then PW.Hooks.Changed() end
        PW.Say(PackwiseDB.enabled and "Packwise opens in place of your bags." or "Using the game's own bags. Type /pack on to switch back.")
    elseif command == "reset" then
        Bag.ResetPosition()
    else
        PW.Say("Commands:")
        for index, line in ipairs(HELP) do
            if index == 4 then line = line:format(PackwiseDB.columns) elseif index == 5 then line = line:format(PackwiseDB.scale) end
            print("  " .. line)
        end
    end
end
