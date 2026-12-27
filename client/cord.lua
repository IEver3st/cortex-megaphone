MegaphoneCord = {}
local K = MegaphoneCord
local LONG <const>, SHORT <const> = 'cx_megaphone_cable', 'cx_megaphone_cable_end'
local FINE <const>, REST <const>, BATCH <const> = 8, 18, 9
local LINKS <const> = FINE + REST
local RANGE <const>, STILL <const>, JUMP <const>, HAIR <const> = 25.0, 0.002, 0.15, 0.0008 ^ 2
local RADIUS <const>, STIFF <const>, LOW <const>, RISE <const> = 0.045, 0.07, 0.32, 0.54
local MIC_IN <const> = -0.050
local DEGREES <const> = 180.0 / math.pi
local live, running, long, short = {}, false, nil, nil
local weights, xs, ys, zs, px, py, pz, run = {}, {}, {}, {}, {}, {}, {}, {}

for i = 0, LINKS do
    xs[i], ys[i], zs[i] = 0.0, 0.0, 0.0
end
for i = 0, REST do
    local t = i / REST
    local u = 1.0 - t
    weights[i] = { u ^ 4, 4.0 * u ^ 3 * t, 6.0 * u ^ 2 * t ^ 2, 4.0 * u * t ^ 3, t ^ 4 }
    px[i], py[i], pz[i], run[i] = 0.0, 0.0, 0.0, 0.0
end

local function path(from, out, to, down, low, high)
    local sin, cosine, root = math.sin, math.cos, math.sqrt
    local lift = math.min(1.0, math.max(0.0, (to.z - from.z - LOW) / RISE))
    local turn = low.turn + (high.turn - low.turn) * lift
    turn = turn * (1.0 / #turn)
    out = out * (1.0 / #out)
    local along = turn.x * out.x + turn.y * out.y + turn.z * out.z
    local side = turn - out * along
    side = side * (1.0 / math.max(0.001, #side))
    local step = math.acos(math.max(-1.0, math.min(1.0, along))) / FINE
    local fx, fy, fz, ox, oy, oz, sx, sy, sz = from.x, from.y, from.z, out.x, out.y, out.z, side.x, side.y, side.z
    xs[0], ys[0], zs[0] = fx, fy, fz
    for i = 1, FINE do
        local f, s = RADIUS * sin(step * i), RADIUS * (1.0 - cosine(step * i))
        xs[i], ys[i], zs[i] = fx + ox * f + sx * s, fy + oy * f + sy * s, fz + oz * f + sz * s
    end
    local start = vector3(xs[FINE], ys[FINE], zs[FINE])
    local p, s = start + turn * (low.reach + (high.reach - low.reach) * lift), to + down * STIFF
    local q = (start + to) * 0.5 + low.bend + (high.bend - low.bend) * lift
    local ax, ay, az, bx, by, bz, cx, cy, cz = start.x, start.y, start.z, p.x, p.y, p.z, q.x, q.y, q.z
    local dx, dy, dz, ex, ey, ez = s.x, s.y, s.z, to.x, to.y, to.z
    local lx, ly, lz, total = ax, ay, az, 0.0
    px[0], py[0], pz[0] = ax, ay, az
    for i = 1, REST do
        local w = weights[i]
        local a, b, c, d, e = w[1], w[2], w[3], w[4], w[5]
        local x = ax * a + bx * b + cx * c + dx * d + ex * e
        local y = ay * a + by * b + cy * c + dy * d + ey * e
        local z = az * a + bz * b + cz * c + dz * d + ez * e
        local vx, vy, vz = x - lx, y - ly, z - lz
        total = total + root(vx * vx + vy * vy + vz * vz)
        px[i], py[i], pz[i], run[i] = x, y, z, total
        lx, ly, lz = x, y, z
    end
    local gap, k = total / REST, 1
    for i = 1, REST do
        local goal = gap * i
        while k < REST and run[k] < goal do k = k + 1 end
        local j, before = k - 1, run[k - 1]
        local t = math.min(1.0, (goal - before) / math.max(1e-6, run[k] - before))
        local x, y, z = px[j], py[j], pz[j]
        xs[FINE + i], ys[FINE + i], zs[FINE + i] = x + (px[k] - x) * t, y + (py[k] - y) * t, z + (pz[k] - z) * t
    end
end

local function place(ped, links, from, out, to, down, cord)
    path(from, out, to, down, cord.low, cord.high)
    local atan, root, attach = math.atan, math.sqrt, AttachEntityToEntity
    local lx, ly, lz = xs[0], ys[0], zs[0]
    local ax, ay, az, bx, by, bz = cord.ax, cord.ay, cord.az, cord.bx, cord.by, cord.bz
    for i = 1, #links do
        local x, y, z = xs[i], ys[i], zs[i]
        local sx, sy, sz, ex, ey, ez = lx - ax[i], ly - ay[i], lz - az[i], x - bx[i], y - by[i], z - bz[i]
        if sx * sx + sy * sy + sz * sz > HAIR or ex * ex + ey * ey + ez * ez > HAIR then
            local vx, vy, vz = x - lx, y - ly, z - lz
            attach(links[i], ped, -1, (x + lx) * 0.5, (y + ly) * 0.5, (z + lz) * 0.5,
                atan(root(vx * vx + vy * vy), vz) * DEGREES, 0.0, atan(vx, -vy) * DEGREES, false, false, false, true, 2, true)
            ax[i], ay[i], az[i], bx[i], by[i], bz[i] = lx, ly, lz, x, y, z
        end
        lx, ly, lz = x, y, z
    end
end

local function cut(cord)
    for _, link in ipairs(cord.links) do
        if DoesEntityExist(link) then
            DetachEntity(link, false, true)
            DeleteEntity(link)
        end
    end
    cord.links, cord.from, cord.lastFrom, cord.lastTo = {}, nil, nil, nil
    cord.skipped, cord.restUntil = nil, nil
end

local function present(rig)
    return DoesEntityExist(rig.ped) and DoesEntityExist(rig.prop) and DoesEntityExist(rig.mic)
end

local function grow(rig, cord)
    local at = GetEntityCoords(rig.ped)
    for _ = 1, math.min(BATCH, LINKS - #cord.links) do
        local link = CreateObjectNoOffset(#cord.links < FINE and short or long, at.x, at.y, at.z - 5.0, false, false, false)
        if not link or link == 0 then return end
        SetEntityCollision(link, false, false)
        local i = #cord.links + 1
        cord.links[i] = link
        cord.ax[i], cord.ay[i], cord.az[i], cord.bx[i], cord.by[i], cord.bz[i] = 1e3, 1e3, 1e3, 1e3, 1e3, 1e3
    end
    cord.from = nil
end

local function ahead(now, last)
    local step = now - (last or now)
    return #step < JUMP and step or now - now
end

local function along(v, right, forward, up)
    local x, y, z = v.x, v.y, v.z
    return vector3(x * right.x + y * right.y + z * right.z, x * forward.x + y * forward.y + z * forward.z, x * up.x + y * up.y + z * up.z)
end

local function draw(rig, cord, now)
    if now >= cord.check then
        cord.check = now + 250
        if not present(rig) then return K.remove(rig) end
        cord.near = #(GetEntityCoords(rig.ped) - GetFinalRenderedCamCoord()) <= RANGE
        if not cord.near then cut(cord) end
    end
    if not cord.near then return end
    if cord.restUntil and now < cord.restUntil and rig.steady and IsPedStill(rig.ped) then
        cord.skipped = (cord.skipped or 0) + 1
        return
    end
    cord.restUntil = nil
    if #cord.links < LINKS then
        if not present(rig) then return K.remove(rig) end
        grow(rig, cord)
    end
    local socket = cord.socket
    local forward, right, up, origin = GetEntityMatrix(rig.ped)
    local hornForward, hornRight, hornUp, horn = GetEntityMatrix(rig.prop)
    local _, _, micUp, mic = GetEntityMatrix(rig.mic)
    local from = along(horn + hornRight * socket.x + hornForward * socket.y + hornUp * socket.z - origin, right, forward, up)
    local to = along(mic + micUp * MIC_IN - origin, right, forward, up)
    local leadFrom, leadTo = ahead(from, cord.lastFrom), ahead(to, cord.lastTo)
    if cord.skipped then
        local scale = 1.0 / (cord.skipped + 1)
        leadFrom, leadTo, cord.skipped = leadFrom * scale, leadTo * scale, nil
    end
    cord.lastFrom, cord.lastTo = from, to
    local start, finish = from + leadFrom, to + leadTo
    local tolerance = STILL
    if rig.steady and #cord.links == LINKS and #leadFrom < 0.0012 and #leadTo < 0.0012 then
        cord.restUntil = now + 40
        tolerance = 0.0028
    end
    if cord.from and #(start - cord.from) < tolerance and #(finish - cord.to) < tolerance then return end
    if not present(rig) then return K.remove(rig) end
    cord.from, cord.to = start, finish
    local out = along(hornRight * socket.out, right, forward, up)
    local down = along(micUp * -1.0, right, forward, up)
    place(rig.ped, cord.links, start, out, finish, down, cord)
end

local function ready()
    long, short = GetHashKey(LONG), GetHashKey(SHORT)
    RequestModel(long)
    RequestModel(short)
    local deadline = GetGameTimer() + 4000
    while not (HasModelLoaded(long) and HasModelLoaded(short)) do
        if GetGameTimer() > deadline then return false end
        Wait(0)
    end
    return true
end

local function shape(pose)
    return { turn = vector3(pose.turn[1], pose.turn[2], pose.turn[3]), reach = pose.reach, bend = vector3(pose.bend[1], pose.bend[2], pose.bend[3]) }
end

function K.add(rig, socket)
    live[rig] = { socket = socket, low = shape(socket.low), high = shape(socket.high), links = {}, check = 0, near = false,
        ax = {}, ay = {}, az = {}, bx = {}, by = {}, bz = {} }
    if running then return end
    running = true
    CreateThread(function()
        if ready() then
            while next(live) do
                local now = GetGameTimer()
                for held, cord in pairs(live) do draw(held, cord, now) end
                Wait(0)
            end
        end
        SetModelAsNoLongerNeeded(long)
        SetModelAsNoLongerNeeded(short)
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

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for rig in pairs(live) do K.remove(rig) end
end)
