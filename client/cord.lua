MegaphoneCord = {}
local K = MegaphoneCord
local LENGTH <const>, CLEAR <const>, REACH <const> = 1.0, 0.19, 25.0
local PROBES <const> = { 0.25, 0.4, 0.5, 0.6, 0.75 }
local live, running, textured = {}, false, false

local function points(ped, a, b, count)
    local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
    local span = math.sqrt(dx * dx + dy * dy + dz * dz)
    local sag, bow = math.sqrt(math.max(0.0, 0.375 * span * (LENGTH - span))), 0.0
    for _, t in ipairs(PROBES) do
        local near = math.min(1.0, math.max(0.0, (0.3 - math.abs(a.x + dx * t)) * 10.0))
        bow = math.max(bow, near * (CLEAR - a.y - dy * t) / (4.0 * t * (1.0 - t)))
    end
    local heading, at = math.rad(GetEntityHeading(ped)), GetEntityCoords(ped) + GetEntityVelocity(ped) * GetFrameTime()
    local c, s, out = math.cos(heading), math.sin(heading), {}
    for i = 0, count - 1 do
        local t = i / (count - 1)
        local arc = 4.0 * t * (1.0 - t)
        local x, y = a.x + dx * t, a.y + dy * t + bow * arc
        out[i] = vector3(at.x + x * c - y * s, at.y + x * s + y * c, at.z + a.z + dz * t - sag * arc)
    end
    return out
end

local function ends(rig, socket)
    local from = GetOffsetFromEntityInWorldCoords(rig.prop, socket.x, socket.y, socket.z)
    local to = GetOffsetFromEntityInWorldCoords(rig.mic, 0.0, 0.0, -0.075)
    return GetOffsetFromEntityGivenWorldCoords(rig.ped, from.x, from.y, from.z), GetOffsetFromEntityGivenWorldCoords(rig.ped, to.x, to.y, to.z), from
end

local function cut(cord)
    if cord.rope and DoesRopeExist(cord.rope) then DeleteRope(cord.rope) end
    cord.rope = nil
end

local function draw(rig, cord)
    if #(GetEntityCoords(rig.ped) - GetFinalRenderedCamCoord()) > REACH then return cut(cord) end
    local a, b, from = ends(rig, cord.socket)
    if not cord.rope then
        local rope = AddRope(from.x, from.y, from.z, 0.0, 0.0, 0.0, LENGTH, 4, LENGTH, 0.5, 1.0, false, false, false, 1.0, false)
        if not rope or rope == 0 then return end
        cord.rope, cord.count = rope, GetRopeVertexCount(rope)
        ActivatePhysics(rope)
    end
    if cord.count < 2 then return end
    for i, p in pairs(points(rig.ped, a, b, cord.count)) do PinRopeVertex(cord.rope, i, p.x, p.y, p.z) end
end

local function textures()
    if textured then return true end
    RopeLoadTextures()
    local deadline = GetGameTimer() + 1000
    while not RopeAreTexturesLoaded() do
        if GetGameTimer() > deadline then return false end
        Wait(0)
    end
    textured = true
    return true
end

function K.add(rig, socket)
    live[rig] = { socket = socket }
    if running then return end
    running = true
    CreateThread(function()
        if textures() then
            while next(live) do
                for held, cord in pairs(live) do
                    if DoesEntityExist(held.ped) and DoesEntityExist(held.prop) and DoesEntityExist(held.mic) then draw(held, cord) else K.remove(held) end
                end
                Wait(0)
            end
        end
        for held in pairs(live) do live[held] = nil end
        running = false
    end)
end

function K.remove(rig)
    local cord = live[rig]
    if not cord then return end
    cut(cord)
    live[rig] = nil
end
