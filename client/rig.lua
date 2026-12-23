local C, D, T = Config, DeviceDomain, MegaphoneModels
local STOCK_DICT = 'amb@world_human_mobile_film_shocking@female@base'
local RIGHT, LEFT = 57005, 18905
local FEMALE = D.hash(GetHashKey('mp_f_freemode_01'))

MegaphoneRig = {}
local R = MegaphoneRig

R.custom = C.prop.model ~= 'cx_megaphone'
local function tuned()
    local prop, anim, o, r = C.prop, C.anim, C.prop.offset, C.prop.rotation
    return prop.bone ~= 28422 or o.x ~= 0 or o.y ~= 0 or o.z ~= 0 or r.x ~= 0 or r.y ~= 0 or r.z ~= 80
        or anim.dict ~= STOCK_DICT or anim.clip ~= 'base' or anim.flag ~= 49
end
R.stock = R.custom or tuned() or MegaphoneClips == nil

local function waitFor(load, check, timeout, wanted)
    load()
    local deadline = GetGameTimer() + timeout
    while not check() do
        if GetGameTimer() > deadline or (wanted and not wanted()) then return false end
        Wait(0)
    end
    return true
end

local function loadModel(name, timeout, wanted)
    local hash = type(name) == 'number' and name or GetHashKey(name)
    if not IsModelInCdimage(hash) then return nil end
    if waitFor(function() RequestModel(hash) end, function() return HasModelLoaded(hash) end, timeout, wanted) then return hash end
    SetModelAsNoLongerNeeded(hash)
end

function R.hashes()
    local list, seen = {}, {}
    local function add(name)
        local hash = name and GetHashKey(name)
        if hash and not seen[hash] then seen[hash] = true; list[#list + 1] = hash end
    end
    add(C.prop.model)
    if C.prop.fallback then add(C.prop.fallback) end
    for _, family in ipairs(T.order) do
        for _, finish in ipairs(T.families[family].finishes) do add(T.model(family .. ':' .. finish)) end
    end
    add(T.mic)
    return list
end

function R.load(style, timeout, wanted)
    local family = T.parse(style)
    if family and not R.custom then
        local hash = loadModel(T.model(style), timeout, wanted)
        if hash then
            local mic = T.families[family].mic and not R.stock and loadModel(T.mic, timeout, wanted) or nil
            return { model = hash, mic = mic, style = style, family = family }
        end
        if wanted and not wanted() then return nil end
    end
    local tried = family and not R.custom and T.model(style) or nil
    for _, name in ipairs({ C.prop.model, C.prop.fallback or nil }) do
        if wanted and not wanted() then return nil end
        local hash = name ~= tried and loadModel(name, timeout, wanted)
        if hash then return { model = hash, style = style, family = 'patrol', plain = true } end
    end
end

function R.free(load)
    if not load then return end
    SetModelAsNoLongerNeeded(load.model)
    if load.mic then SetModelAsNoLongerNeeded(load.mic) end
end

local function sex(ped) return D.hash(GetEntityModel(ped)) == FEMALE and 'f' or 'm' end

local function fits(ped, load)
    if load.plain or R.stock then return nil end
    local entry = MegaphoneClips.fits[load.family]
    return entry and entry[sex(ped)]
end

local function put(ped, model, bone, fit)
    local at = GetEntityCoords(ped)
    local object = CreateObject(model, at.x, at.y, at.z + 0.2, false, false, false)
    if not object or object == 0 then return nil end
    SetEntityCollision(object, false, false)
    local ok, err = pcall(AttachEntityToEntity, object, ped, GetPedBoneIndex(ped, bone), fit[1] + 0.0, fit[2] + 0.0, fit[3] + 0.0,
        fit[4] + 0.0, fit[5] + 0.0, fit[6] + 0.0, true, true, false, true, 2, true)
    if not ok then DeleteEntity(object); error(err, 0) end
    return object
end

local function plain(ped, model)
    local at = GetEntityCoords(ped)
    local object = CreateObject(model, at.x, at.y, at.z + 0.2, false, false, false)
    if not object or object == 0 then return nil end
    SetEntityCollision(object, false, false)
    return object
end

function R.attach(ped, load)
    local rig = { ped = ped, style = load.style, family = load.family, plain = load.plain }
    local fit = fits(ped, load)
    if fit then
        rig.prop = put(ped, load.model, RIGHT, fit.R)
        if load.mic and fit.L and rig.prop then rig.mic = put(ped, load.mic, LEFT, fit.L) end
    else
        rig.prop = plain(ped, load.model)
    end
    return rig.prop and rig or nil
end

function R.seat(ped, rig)
    if not rig.plain and not R.stock then
        if C.cord ~= false and rig.mic then MegaphoneCord.add(rig, T.families[rig.family].socket) end
        return
    end
    local o, r = C.prop.offset, C.prop.rotation
    AttachEntityToEntity(rig.prop, ped, GetPedBoneIndex(ped, C.prop.bone), o.x + 0.0, o.y + 0.0, o.z + 0.0,
        r.x + 0.0, r.y + 0.0, r.z + 0.0, true, true, false, true, 1, true)
end

local function drop(entity)
    if entity and DoesEntityExist(entity) then
        DetachEntity(entity, false, true)
        DeleteEntity(entity)
    end
end

function R.remove(rig)
    if not rig then return end
    MegaphoneCord.remove(rig)
    drop(rig.mic)
    drop(rig.prop)
    rig.mic, rig.prop = nil, nil
end

function R.held(rig, ped)
    return rig ~= nil and rig.prop ~= nil and DoesEntityExist(rig.prop) and IsEntityAttachedToEntity(rig.prop, ped)
end

MegaphonePose = {}
local P = MegaphonePose
P.__index = P

function P.dict(ped, family)
    if R.stock then return C.anim.dict end
    return MegaphoneClips.dicts[sex(ped)], ('%s_'):format(family)
end

function P.request(ped, load, timeout)
    local dict, prefix = C.anim.dict, nil
    if not load.plain then dict, prefix = P.dict(ped, load.family) end
    if waitFor(function() RequestAnimDict(dict) end, function() return HasAnimDictLoaded(dict) end, timeout) then return dict, prefix end
    if prefix then
        RequestAnimDict(C.anim.dict)
        if waitFor(function() end, function() return HasAnimDictLoaded(C.anim.dict) end, timeout) then load.plain = true; return C.anim.dict end
    end
end

function P.new(ped, dict, prefix)
    return setmetatable({ ped = ped, dict = dict, prefix = prefix, state = 'none', until_ = 0, raised = false, since = 0 }, P)
end

function P:clip(name) return self.prefix and self.prefix .. name or C.anim.clip end

function P:run(name, loop, blend)
    self.state, self.since = name, GetGameTimer()
    local flag = not self.prefix and C.anim.flag or loop and 49 or 50
    TaskPlayAnim(self.ped, self.dict, self:clip(name), blend or 4.0, blend or 4.0, -1, flag, 0.0, false, false, false)
    self.until_ = loop and 0 or GetGameTimer() + math.floor((self.prefix and MegaphoneClips.lengths[name] or 0) * 1000)
end

local AFTER = { draw = 'low', down = 'low', up = 'talk' }

function P:begin()
    if self.prefix then self:run('draw', false, 8.0) else self:run('talk', true) end
end

function P:raise(on)
    if self.raised == on then return end
    self.raised = on
    if self.prefix then self:tick(GetGameTimer()) end
end

function P:tick(now)
    if not self.prefix then return end
    if AFTER[self.state] then
        if now < self.until_ - 60 then return end
        self:run(AFTER[self.state], true, 6.0)
    end
    if self.raised and self.state == 'low' then self:run('up', false, 6.0)
    elseif not self.raised and self.state == 'talk' then self:run('down', false, 6.0) end
end

function P:playing()
    return GetGameTimer() - self.since < 150 or IsEntityPlayingAnim(self.ped, self.dict, self:clip(self.state), 3)
end

function P:resume()
    if self.prefix then self:run(self.raised and 'talk' or 'low', true) else self:run('talk', true) end
end

function P:stow()
    if not self.prefix then self:stop(); return 0 end
    self:run('stow', false, 8.0)
    return math.max(0, self.until_ - GetGameTimer())
end

function P:stop(keep)
    if self.state ~= 'none' then StopAnimTask(self.ped, self.dict, self:clip(self.state), 3.0) end
    self.state = 'none'
    if not keep then RemoveAnimDict(self.dict) end
end
