local C, T, M = Config, MegaphoneModels, Megaphone
local ID = 'cortex_megaphone'
local pendingStyle, sending = nil, false
local opening = false

function M.menuReady(kind)
    if kind == 'vehicle' then return C.callouts.enabled and M.features ~= nil and M.features.callouts == true end
    return not MegaphoneRig.custom and (C.modelMenu or C.callouts.enabled)
end

function M.loadFeatures()
    CreateThread(function()
        local result = M.request('features')
        if result.ok and type(result.data) == 'table' then
            M.features = result.data
            if type(result.data.families) == 'table' then M.families = result.data.families end
        end
    end)
end

local function families()
    local list = {}
    for _, family in ipairs(T.order) do
        if T.setting(family).enabled ~= false and (not M.families or M.families[family]) then list[#list + 1] = family end
    end
    return list
end

local function push()
    if sending then return end
    sending = true
    CreateThread(function()
        while pendingStyle do
            Wait(350)
            local style = pendingStyle
            pendingStyle = nil
            local result = M.holding and M.request('style', { style = style }) or { ok = true }
            if result.ok then if not pendingStyle then M.settled(style) end
            elseif result.error and result.error.code == 'RATE_LIMITED' then pendingStyle = pendingStyle or style
            elseif M.holding and not pendingStyle then
                M.notify('model_denied')
                M.loadFeatures()
                if M.accepted and M.accepted ~= M.style then
                    if M.families then M.families[(T.parse(M.accepted))] = true end
                    M.swap(M.accepted, true)
                end
                M.settled(M.accepted)
                M.closeMenu()
            end
        end
        sending = false
    end)
end

function M.choose(style)
    if not M.holding then
        if not T.enabled(style) then return false end
        M.style = style
        SetResourceKvp('style', style)
        SetResourceKvp('style:' .. T.parse(style), style)
        return true
    end
    if not M.swap(style, M.pick ~= nil) then return false end
    SetResourceKvp('style:' .. T.parse(style), style)
    pendingStyle = style
    push()
    return true
end

local function labels(prefix, names)
    local values = {}
    for index, name in ipairs(names) do values[index] = L(prefix .. name) end
    return values
end

local function indexOf(list, value)
    for index, entry in ipairs(list) do if entry == value then return index end end
    return 1
end

local function rows(kind)
    local options = {}
    local family = T.parse(M.style)
    if kind == 'handheld' and C.modelMenu and not MegaphoneRig.custom then
        local list = families()
        options[#options + 1] = {
            label = L('menu.model'), description = L('model.' .. family .. '.help'), icon = 'box', values = labels('model.', list),
            defaultIndex = indexOf(list, family), close = false, args = { kind = 'model' },
        }
        local _, finish = T.parse(M.style)
        options[#options + 1] = {
            label = L('menu.finish'), icon = 'palette', values = labels('finish.', T.families[family].finishes),
            defaultIndex = indexOf(T.families[family].finishes, finish), close = false, args = { kind = 'finish' },
        }
    end
    if C.callouts.enabled and M.features and M.features.callouts then
        for _, id in ipairs(C.callouts.list) do
            local callout = T.callouts[id]
            if callout and (not callout.mode or callout.mode == kind) then
                options[#options + 1] = {
                    label = L('callout.' .. id), description = callout.crowd and C.callouts.crowd.enabled and L('callout.crowd.' .. callout.crowd) or nil,
                    icon = 'megaphone', close = false, args = { kind = 'callout', id = id },
                }
            end
        end
    end
    return options
end

local function scroll(_, index, args)
    if type(args) ~= 'table' then return end
    if args.kind == 'model' then
        local family = families()[index]
        if not family then return end
        local saved = GetResourceKvpString('style:' .. family)
        local style = T.parse(saved) == family and saved or T.first(family)
        CreateThread(function()
            if M.choose(style) and M.menuOpen then lib.setMenuOptions(ID, rows('handheld')) end
        end)
    elseif args.kind == 'finish' then
        local family = T.parse(M.style)
        local finish = T.families[family].finishes[index]
        if finish then CreateThread(function() M.choose(family .. ':' .. finish) end) end
    end
end

function M.closeMenu()
    if not M.menuOpen then return end
    M.menuOpen, M.menuClosedAt = false, GetGameTimer()
    if lib and lib.hideMenu then pcall(lib.hideMenu, false) end
end

function M.openMenu()
    if M.menuOpen then M.closeMenu(); return end
    if opening or not (lib and lib.registerMenu) then return end
    local payload = M.context()
    if not payload then return end
    opening = true
    CreateThread(function()
        local result = M.request('features', payload)
        opening = false
        if result.ok and type(result.data) == 'table' then
            M.features = result.data
            if type(result.data.families) == 'table' then M.families = result.data.families end
        end
        local current = M.context()
        if not current or current.mode ~= payload.mode then return end
        local options = rows(payload.mode)
        if #options == 0 then return end
        lib.registerMenu({
            id = ID, title = L(payload.mode == 'vehicle' and 'overlay.vehicle' or 'overlay.megaphone'), options = options, gameControls = true,
            onSideScroll = scroll,
            onClose = function() M.menuOpen, M.menuClosedAt = false, GetGameTimer() end,
        }, function(_, _, args)
            if type(args) == 'table' and args.kind == 'callout' then CreateThread(function() M.shout(args.id) end) end
        end)
        M.menuOpen = lib.showMenu(ID) ~= false
    end)
end

CreateThread(function()
    while not M.stopped do
        if M.menuOpen and not M.context() then M.closeMenu() end
        Wait(M.menuOpen and 250 or 1000)
    end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() then M.closeMenu() end
end)
