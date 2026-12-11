--[[
  R1K0V · Rivals Skin Changer  ·  v1.0
]]

local PREV = _G.RivalsSkins
if PREV and PREV.stop then
    pcall(PREV.stop)
end

local CFG = {
    toggleKey = 0xA1,
    dir = "rivals_skins",
    allowMisfit = true,
    rows = 14,
    startOpen = true,
}

local Players = game:GetService("Players")


local O = { children = 0x70, parent = 0x60, name = 0x68, primary = 0x240, scale = 0x144, loaded = 0x130 }
local PRIMARY_SLOT = false

local L = { gcTT = 1, strLen = 0x14, strText = 0x18, tMask = 3, tLsz = 4, tSizeArr = 8, tArr = 0x18, tNode = 0x10 }

local S = {
    running = true,
    dead = false,
    stopReq = false,
    inTick = false,
    enabled = true,
    wasEnabled = false,
    status = "starting",
    statusOk = true,
    uiDirty = true,
    desired = {},
    desiredChanged = false,
    picksPending = false,
    queue = {},
    applied = {},
    over = {},
    retry = {},
    defRetry = {},
    defFails = {},
    unsafe = {},
    equipped = {},
    invWeapons = {},
    weapons = {},
    skins = {},
    skinIndex = {},
    skinsByWeapon = {},
    folders = {},
    root = nil,
    offsetsOk = false,
    loadedOk = false,
    world = 0,
    journalChecked = false,
    fpB = 0,
    fpE = 0,
    donors = nil,
    donorsAt = 0,
    catalogGrew = false,
    verifyAt = nil,
    learned = {},
    ownersTried = false,
    log = {},
}

local Core = {}
local Cos = {}
S.cos = {
    desired = { charm = {}, finisher = {} },
    applied = { charm = {}, finisher = {} },
    lists = { charm = {}, finisher = {} },
    cache = {},
    retry = {},
}
local Defs = {}
local UI = { items = {}, buttons = {}, x = 240, y = 120, open = true }

local function log(fmt, ...)
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    local t = S.log
    t[#t + 1] = string.format("%.1f %s", os.clock(), msg)
    if #t > 300 then table.remove(t, 1) end
end

local function setStatus(ok, fmt, ...)
    local good, msg = pcall(string.format, fmt, ...)
    if not good then msg = tostring(fmt) end
    if S.status ~= msg or S.statusOk ~= ok then
        S.status = msg
        S.statusOk = ok
        S.uiDirty = true
        log("status: %s", msg)
    end
end

local function rp(a)
    return memory_read("uintptr", a) or 0
end

local function wp(a, v)
    memory_write("uintptr", a, v)
end

local function rb(a)
    return memory_read("byte", a) or 0
end

local function okp(p)
    return p ~= nil and p > 0x10000 and p < 0x7FFFFFFFFFFF
end

local function ptrOrZero(p)
    return p == 0 or okp(p)
end

local function ru32slow(a)
    return rb(a) + rb(a + 1) * 256 + rb(a + 2) * 65536 + rb(a + 3) * 16777216
end

local FAST32 = false
do
    local dm = game.Address or 0
    if dm > 0x10000 then
        local same, nonzero = true, false
        for k = 0, 7 do
            local a = dm + k * 8
            local ok, v = pcall(memory_read, "uint", a)
            if not ok or type(v) ~= "number" or v ~= ru32slow(a) then
                same = false
                break
            end
            if v ~= 0 then nonzero = true end
        end
        FAST32 = same and nonzero
    end
    S.fast32 = FAST32
    log("fast 32-bit reads: %s", tostring(FAST32))
end

local function ru32(a)
    if FAST32 then return memory_read("uint", a) or 0 end
    return ru32slow(a)
end

local function gctt(p)
    return rb(p + L.gcTT)
end

local function tlsz(t)
    local m = rb(t + L.tMask)
    if m == 0 then return 0 end
    if m < 255 then
        local n = m + 1
        local lsz = 0
        while n > 1 do
            if n % 2 ~= 0 then return nil end
            n = n / 2
            lsz += 1
        end
        return lsz
    end
    local v = rb(t + L.tLsz)
    if v >= 8 and v <= 10 then return v end
    return nil
end

local function bytes(a, n)
    local t = table.create(n)
    local i = 0
    if FAST32 then
        while i + 4 <= n do
            local w = memory_read("uint", a + i) or 0
            t[i + 1] = string.char(w % 256)
            t[i + 2] = string.char(math.floor(w / 256) % 256)
            t[i + 3] = string.char(math.floor(w / 65536) % 256)
            t[i + 4] = string.char(math.floor(w / 16777216) % 256)
            i += 4
        end
    end
    while i < n do
        t[i + 1] = string.char(rb(a + i))
        i += 1
    end
    return table.concat(t)
end

local sliceAt = os.clock()
local function breathe()
    if S.inTick and os.clock() - sliceAt > 0.004 then
        task.wait()
        sliceAt = os.clock()
    end
end

local CATEGORY = {}
local CATEGORIES = { "All", "Rifles", "Marksman", "Shotguns", "Pistols", "Heavy", "Melee", "Utility", "Charms", "Finishers" }

do
    local function cat(name, list)
        for w in string.gmatch(list, "[^|]+") do
            CATEGORY[w] = name
        end
    end
    cat("Rifles", "Assault Rifle|Burst Rifle|Energy Rifle|Permafrost|Wildcat|Distortion|Gunblade|Paintball Gun|Flamethrower")
    cat("Marksman", "Sniper|Bow|Crossbow")
    cat("Shotguns", "Shotgun|Shorty")
    cat("Pistols", "Handgun|Energy Pistols|Revolver|Uzi|Spray|Flare Gun|Exogun|Slingshot|Warper|Daggers|Glass Cannon")
    cat("Heavy", "Minigun|RPG|Grenade Launcher")
    cat("Melee", "Knife|Katana|Fists|Battle Axe|Maul|Chainsaw|Scythe|Spear|Trowel|Riot Shield")
end

local nameCache = {}
local nameCacheAt = os.clock()

local function stdstr(p)
    local size = rp(p + 0x10)
    local cap = rp(p + 0x18)
    if size == 0 or size > 128 or cap < size then return nil end
    local d = p
    if cap > 15 then
        d = rp(p)
        if not okp(d) then return nil end
    end
    return bytes(d, size)
end

local function nameFresh(inst)
    if not okp(inst) then return "" end
    local np = rp(inst + O.name)
    if not okp(np) then return "" end
    return stdstr(np) or ""
end

local function nameOf(inst)
    if not okp(inst) then return "" end
    local np = rp(inst + O.name)
    if not okp(np) then return "" end
    local c = nameCache[np]
    if c then return c end
    local s = stdstr(np) or ""
    if s ~= "" then nameCache[np] = s end
    return s
end

local function readVec(parent)
    if not okp(parent) then return nil end
    local start = rp(parent + O.children)
    if not okp(start) then return nil end
    local b, e, c = rp(start), rp(start + 8), rp(start + 16)
    if not okp(b) or e < b or c < e or (e - b) % 16 ~= 0 then return nil end
    local n = (e - b) / 16
    if n > 4096 then return nil end
    return { start = start, b = b, e = e, n = n }
end

local function kids(parent)
    local h = readVec(parent)
    if not h then return nil end
    local t = {}
    for i = 0, h.n - 1 do
        local p = rp(h.b + i * 16)
        if okp(p) then t[#t + 1] = p end
    end
    return t, h
end

local function children(parent)
    local out = {}
    local list = kids(parent)
    if not list then return out end
    for i = 1, #list do
        local n = nameOf(list[i])
        if n ~= "" then out[#out + 1] = { addr = list[i], name = n } end
    end
    return out
end

local function findChild(parent, name)
    local list = kids(parent)
    if not list then return 0 end
    for i = 1, #list do
        if nameOf(list[i]) == name then return list[i] end
    end
    return 0
end

local function parentOf(inst)
    if not okp(inst) then return 0 end
    return rp(inst + O.parent)
end

local function swapContents(a, b)
    if not okp(a) or not okp(b) or a == b then return false end
    local cs = O.children
    local ca0, ca1 = rp(a + cs), rp(a + cs + 8)
    local cb0, cb1 = rp(b + cs), rp(b + cs + 8)
    if not okp(ca0) or not okp(cb0) or not ptrOrZero(ca1) or not ptrOrZero(cb1) then return false end
    local sa = kids(a)
    local sb = kids(b)
    if not sa or not sb then return false end

    wp(a + cs, cb0)
    wp(a + cs + 8, cb1)
    wp(b + cs, ca0)
    wp(b + cs + 8, ca1)
    for i = 1, #sb do wp(sb[i] + O.parent, a) end
    for i = 1, #sa do wp(sa[i] + O.parent, b) end

    local pp = O.primary
    local pa0, pa1 = rp(a + pp), rp(a + pp + 8)
    local pb0, pb1 = rp(b + pp), rp(b + pp + 8)
    if PRIMARY_SLOT and ptrOrZero(pa0) and ptrOrZero(pa1) and ptrOrZero(pb0) and ptrOrZero(pb1) then
        wp(a + pp, pb0)
        wp(a + pp + 8, pb1)
        wp(b + pp, pa0)
        wp(b + pp + 8, pa1)
    end
    local fa = memory_read("float", a + O.scale) or 0
    local fb = memory_read("float", b + O.scale) or 0
    if fa > 0 and fb > 0 and fa ~= fb then
        memory_write("float", a + O.scale, fb)
        memory_write("float", b + O.scale, fa)
    end
    return true
end

local function swapNames(a, b)
    if not okp(a) or not okp(b) or a == b then return false end
    local na, nb = rp(a + O.name), rp(b + O.name)
    if not okp(na) or not okp(nb) then return false end
    wp(a + O.name, nb)
    wp(b + O.name, na)
    return true
end

local function swapKids(a, b)
    if not okp(a) or not okp(b) or a == b then return nil end
    local cs = O.children
    local a0, a1 = rp(a + cs), rp(a + cs + 8)
    local b0, b1 = rp(b + cs), rp(b + cs + 8)
    if not okp(a0) or not okp(b0) or a0 == b0 or not ptrOrZero(a1) or not ptrOrZero(b1) then return nil end
    local ka, kb = kids(a), kids(b)
    if not ka or not kb or #ka == 0 or #kb == 0 then return nil end
    wp(a + cs, b0)
    wp(a + cs + 8, b1)
    wp(b + cs, a0)
    wp(b + cs + 8, a1)
    for i = 1, #kb do wp(kb[i] + O.parent, a) end
    for i = 1, #ka do wp(ka[i] + O.parent, b) end
    return { a = a, b = b, ka = a0, kb = b0, ea = a1, eb = b1 }
end

local function undoKids(a, b, ka, kb, ea, eb)
    if not okp(a) or not okp(b) or not okp(ka) or not okp(kb) or not ptrOrZero(ea) or not ptrOrZero(eb) then return false end
    local cs = O.children
    if rp(a + cs) ~= kb or rp(b + cs) ~= ka then return false end
    local la, lb = kids(a) or {}, kids(b) or {}
    wp(a + cs, ka)
    wp(a + cs + 8, ea)
    wp(b + cs, kb)
    wp(b + cs + 8, eb)
    for i = 1, #la do wp(la[i] + O.parent, b) end
    for i = 1, #lb do wp(lb[i] + O.parent, a) end
    return true
end

local function validateOffsets(r)
    if parentOf(r.weapons) ~= r.viewmodels or parentOf(r.viewmodels) ~= r.assets then return false, "parent" end
    local lp = Players.LocalPlayer
    local ps = lp and lp:FindFirstChild("PlayerScripts")
    if not r.fallback and ps and ps.Address ~= r.scripts then return false, "children" end
    local list = kids(r.weapons)
    if not list or #list == 0 then return false, "weapons" end
    local seen = 0
    for i = 1, #list do
        local m = list[i]
        if nameOf(m) ~= "Unobtainable" then
            local sc = memory_read("float", m + O.scale) or 0
            local p0, p1 = rp(m + O.primary), rp(m + O.primary + 8)
            local c0, c1 = rp(m + O.children), rp(m + O.children + 8)
            if sc < 0.01 or sc > 100 or (PRIMARY_SLOT and (not ptrOrZero(p0) or not ptrOrZero(p1))) or not okp(c0) or not ptrOrZero(c1) then
                return false, "model " .. nameOf(m)
            end
            if PRIMARY_SLOT and p0 ~= 0 then
                local p = p0
                local found = false
                for _ = 1, 8 do
                    p = parentOf(p)
                    if p == m then found = true break end
                    if not okp(p) then break end
                end
                if not found then return false, "primary part " .. nameOf(m) end
            end
            seen += 1
            if seen >= 16 then break end
        end
    end
    return seen > 0
end

local function deriveLoaded(r)
    local vms = findChild(findChild(r.scripts, "Modules"), "ViewModels")
    local list = kids(vms)
    if not list or #list == 0 then return false end
    local function test(off)
        local zero, non, val = 0, 0, nil
        for i = 1, #list do
            local v = rp(list[i] + off)
            if v == 0 then
                zero += 1
            elseif val == nil or v == val then
                val = v
                non += 1
            else
                return false, 0, 0
            end
        end
        return true, zero, non
    end
    local ok, zero, non = test(O.loaded)
    if ok and zero > 0 and non > 0 then return true end
    local found = nil
    for off = 0x100, 0x200, 8 do
        local good, z, n = test(off)
        if good and z > 0 and n > 0 then
            if found then return false end
            found = off
        end
    end
    if found then
        log("module-loaded field moved: %x -> %x", O.loaded, found)
        O.loaded = found
        return true
    end
    return ok and (non == 0 or zero > 0)
end

local function isLoaded(module)
    return S.loadedOk and okp(module) and rp(module + O.loaded) ~= 0
end

local function resolve()
    local r = { datamodel = game.Address or 0, player = 0, scripts = 0, assets = 0, viewmodels = 0, weapons = 0, fallback = false, starter = 0 }
    local lp = Players.LocalPlayer
    r.player = lp and lp.Address or 0
    local sp = game:GetService("StarterPlayer")
    local spa = sp and sp.Address or 0
    if okp(r.player) then
        r.scripts = findChild(r.player, "PlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
        if r.assets ~= 0 then r.starter = findChild(spa, "StarterPlayerScripts") end
    end
    if r.assets == 0 then
        r.scripts = findChild(spa, "StarterPlayerScripts")
        r.assets = findChild(r.scripts, "Assets")
        r.fallback = true
    end
    r.viewmodels = findChild(r.assets, "ViewModels")
    r.weapons = findChild(r.viewmodels, "Weapons")
    return r
end

local function rootValid(r)
    return r ~= nil and r.viewmodels ~= 0 and r.weapons ~= 0
end

local function stillValid(r)
    if not rootValid(r) then return false end
    local lp = Players.LocalPlayer
    if r.datamodel ~= (game.Address or 0) or r.player ~= (lp and lp.Address or 0) then return false end
    if parentOf(r.weapons) ~= r.viewmodels then return false end
    if parentOf(r.viewmodels) ~= r.assets then return false end
    if parentOf(r.assets) ~= r.scripts then return false end
    if nameFresh(r.viewmodels) ~= "ViewModels" then return false end
    if r.fallback and okp(r.player) and findChild(findChild(r.player, "PlayerScripts"), "Assets") ~= 0 then return false end
    return true
end

local function journalPath()
    return CFG.dir .. "/journal.txt"
end

local function writeJournal()
    local lines = {}
    for _, ov in pairs(S.over) do
        for i = 1, #ov.writes do
            local w = ov.writes[i]
            lines[#lines + 1] = string.format("W %x %x %x", w.slot, w.orig, w.value)
        end
    end
    for _, ap in pairs(S.applied) do
        if ap.a ~= 0 then
            lines[#lines + 1] = string.format("C %x %x %x %x", ap.a, ap.b, ap.va, ap.vb)
        end
        for i = 1, #ap.names do
            local n = ap.names[i]
            lines[#lines + 1] = string.format("N %x %x %x %x", n.a, n.b, n.pa, n.pb)
        end
    end
    for _, set in pairs(S.cos.applied) do
        for _, rec in pairs(set) do
            if rec.ka then
                lines[#lines + 1] = string.format("K %x %x %x %x %x %x", rec.a, rec.b, rec.ka, rec.kb, rec.ea, rec.eb)
            end
            if rec.na then
                lines[#lines + 1] = string.format("N %x %x %x %x", rec.ma, rec.mb, rec.na, rec.nb)
            end
        end
    end
    if #lines == 0 then
        if isfile(journalPath()) then pcall(delfile, journalPath()) end
        return
    end
    local head = string.format("%s\nO %x %x %x %x %x\n", tostring(game.JobId), O.children, O.parent, O.name, O.primary, O.scale)
    pcall(writefile, journalPath(), head .. table.concat(lines, "\n") .. "\n")
end

local function undoJournal()
    if not isfile(journalPath()) then return end
    local ok, text = pcall(readfile, journalPath())
    pcall(delfile, journalPath())
    if not ok or type(text) ~= "string" then return end
    local lines = {}
    for line in string.gmatch(text, "[^\r\n]+") do lines[#lines + 1] = line end
    if #lines < 3 or lines[1] ~= tostring(game.JobId) then return end
    local o = {}
    for v in string.gmatch(lines[2], "%x+") do o[#o + 1] = tonumber(v, 16) end
    if string.sub(lines[2], 1, 2) ~= "O " or #o ~= 5 then return end
    local keep = { children = O.children, parent = O.parent, name = O.name, primary = O.primary, scale = O.scale }
    O.children, O.parent, O.name, O.primary, O.scale = o[1], o[2], o[3], o[4], o[5]
    local undone = 0
    for i = #lines, 3, -1 do
        local kind = string.sub(lines[i], 1, 1)
        local p = {}
        for v in string.gmatch(string.sub(lines[i], 3), "%x+") do p[#p + 1] = tonumber(v, 16) end
        if kind == "W" and #p == 3 then
            if okp(p[1]) and rp(p[1]) == p[3] then
                wp(p[1], p[2])
                undone += 1
            end
        elseif kind == "C" and #p == 4 then
            if okp(p[1]) and okp(p[2]) and rp(p[1] + O.children) == p[4] and rp(p[2] + O.children) == p[3] then
                if swapContents(p[1], p[2]) then undone += 1 end
            end
        elseif kind == "N" and #p == 4 then
            if okp(p[1]) and okp(p[2]) and rp(p[1] + O.name) == p[4] and rp(p[2] + O.name) == p[3] then
                if swapNames(p[1], p[2]) then undone += 1 end
            end
        elseif kind == "K" and #p == 6 then
            if undoKids(p[1], p[2], p[3], p[4], p[5], p[6]) then undone += 1 end
        end
    end
    for k, v in pairs(keep) do O[k] = v end
    log("undid %d changes left by an earlier session", undone)
end

local function savePicks()
    local names = {}
    for w in pairs(S.desired) do names[#names + 1] = w end
    table.sort(names)
    local parts = {}
    for i = 1, #names do parts[#parts + 1] = names[i] .. ":" .. S.desired[names[i]] end
    pcall(writefile, CFG.dir .. "/picks.txt", table.concat(parts, "|"))
end

local function loadPicks()
    if not isfile(CFG.dir .. "/picks.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/picks.txt")
    if not ok or type(text) ~= "string" then return end
    for item in string.gmatch(text, "[^|]+") do
        local c = string.find(item, ":", 1, true)
        if c and c > 1 and c < #item then
            S.desired[string.sub(item, 1, c - 1)] = string.sub(item, c + 1)
        end
    end
    if next(S.desired) then S.desiredChanged = true end
end

local function saveCos()
    local lines = {}
    for kind, set in pairs(S.cos.desired) do
        for from, to in pairs(set) do
            lines[#lines + 1] = kind .. "\t" .. from .. "\t" .. to
        end
    end
    table.sort(lines)
    pcall(writefile, CFG.dir .. "/cosmetics.txt", table.concat(lines, "\n"))
end

local function loadCos()
    if not isfile(CFG.dir .. "/cosmetics.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/cosmetics.txt")
    if not ok or type(text) ~= "string" then return end
    for line in string.gmatch(text, "[^\r\n]+") do
        local kind, from, to = string.match(line, "^(%a+)\t([^\t]+)\t([^\t]+)$")
        if kind and S.cos.desired[kind] and from ~= to then
            S.cos.desired[kind][from] = to
            S.desiredChanged = true
        end
    end
end

function Core.scan()
    S.scanAt = os.clock()
    local r = S.root
    local weapons = {}
    local skins = {}
    if rootValid(r) then
        local wk = children(r.weapons)
        for i = 1, #wk do
            if wk[i].name ~= "Unobtainable" then weapons[#weapons + 1] = wk[i].name end
        end
        table.sort(weapons)
        local wset = {}
        for i = 1, #weapons do wset[weapons[i]] = true end

        local seen = {}
        local folders = children(r.viewmodels)
        for f = 1, #folders do
            local folder = folders[f]
            if folder.name ~= "Weapons" and folder.name ~= "WIP" and folder.name ~= "Unobtainable" then
                local h = readVec(folder.addr)
                if h then
                    local fc = S.folders[folder.addr]
                    if not (fc and fc.b == h.b and fc.e == h.e) then
                        fc = { b = h.b, e = h.e, names = {} }
                        local list = children(folder.addr)
                        for i = 1, #list do fc.names[#fc.names + 1] = list[i].name end
                        breathe()
                    end
                    for i = 1, #fc.names do
                        local n = fc.names[i]
                        local si = { name = n, folder = folder.name, weapon = "" }
                        if wset[folder.name] then
                            si.weapon = folder.name
                        elseif S.learned[n] and wset[S.learned[n]] then
                            si.weapon = S.learned[n]
                        else
                            local best = 0
                            for k = 1, #weapons do
                                local w = weapons[k]
                                if #n > #w + 1 and #w > best and string.sub(n, -#w) == w and string.sub(n, -#w - 1, -#w - 1) == " " then
                                    si.weapon = w
                                    best = #w
                                end
                            end
                        end
                        skins[#skins + 1] = si
                    end
                    seen[folder.addr] = fc
                end
            end
        end
        S.folders = seen
    end

    table.sort(skins, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        local x = a.folder == a.weapon and 1 or 0
        local y = b.folder == b.weapon and 1 or 0
        return x > y
    end)
    local uniq = {}
    for i = 1, #skins do
        if i == 1 or skins[i].name ~= skins[i - 1].name then uniq[#uniq + 1] = skins[i] end
    end
    skins = uniq

    local changed = #weapons ~= #S.weapons or #skins ~= #S.skins
    if not changed then
        for i = 1, #weapons do
            if weapons[i] ~= S.weapons[i] then changed = true break end
        end
    end
    if not changed then
        for i = 1, #skins do
            if skins[i].name ~= S.skins[i].name or skins[i].folder ~= S.skins[i].folder then changed = true break end
        end
    end
    if not changed then return end

    local index = {}
    local byWeapon = {}
    for i = 1, #skins do
        index[skins[i].name] = skins[i]
        local w = skins[i].weapon
        if w ~= "" then
            local t = byWeapon[w]
            if not t then t = {} byWeapon[w] = t end
            t[#t + 1] = skins[i].name
        end
    end
    S.weapons = weapons
    S.skins = skins
    S.skinIndex = index
    S.skinsByWeapon = byWeapon
    S.catalogGrew = true
    S.uiDirty = true
    log("catalog: %d weapons, %d skins", #weapons, #skins)
end

local EFFECT_FOLDERS = {
    "Misc/MuzzleFlashes", "Misc/SmokeClouds", "Misc/BurningEffects", "Misc/MolotovExplosionEffects",
    "Misc/FlamethrowerFlames", "Misc/FlamethrowerAirblasts", "Misc/DeflectHitEffects",
    "Misc/DeflectActiveEffects", "Misc/BlipEffects", "Misc/ChainsawParticles", "Misc/WarHornEffects",
    "Projectiles", "Throwables",
}

local function effectFolder(path)
    local at = S.root.assets
    for part in string.gmatch(path, "[^/]+") do
        if at == 0 then break end
        at = findChild(at, part)
    end
    return at
end

local cfCache = {}

local function codeVms()
    local r = S.root
    local c = cfCache.vms
    if c and c.root == r and okp(c.addr) and os.clock() - c.at < 5 and nameFresh(c.addr) == "ViewModels" then
        return c.addr
    end
    local addr = findChild(findChild(r.scripts, "Modules"), "ViewModels")
    cfCache.vms = { root = r, addr = addr, at = os.clock() }
    return addr
end

local function codeFolder(weapon)
    local vms = codeVms()
    if vms == 0 then return 0 end
    local r = S.root
    local now = os.clock()
    local c = cfCache[weapon]
    if c and c.root == r and c.vms == vms and now - c.at < 1.5 and okp(c.addr)
        and parentOf(c.addr) == vms and nameFresh(c.addr) == c.name then
        return c.addr
    end
    local name = "Base" .. weapon
    local addr = findChild(vms, name)
    if addr == 0 then
        name = weapon
        addr = findChild(vms, name)
    end
    cfCache[weapon] = { root = r, vms = vms, addr = addr, name = name, at = now }
    return addr
end

local function buildDonors()
    local idx = {}
    local budget = 60000
    local count = 0
    local function walk(inst, depth)
        if depth > 8 or budget < 0 or S.stopReq then return end
        local list = kids(inst)
        if not list then return end
        for i = 1, #list do
            budget -= 1
            if budget < 0 then return end
            local c = list[i]
            local n = nameOf(c)
            if n ~= "" then
                local t = idx[n]
                if not t then
                    t = {}
                    idx[n] = t
                    count += 1
                end
                t[#t + 1] = c
                walk(c, depth + 1)
            end
        end
        breathe()
    end
    walk(S.root.starter, 0)
    S.donors = idx
    S.donorsAt = os.clock()
    S.donorMissed = false
    log("%d donor names indexed", count)
end

local function donorInUse(inst)
    for _, ap in pairs(S.applied) do
        for i = 1, #ap.names do
            if ap.names[i].a == inst or ap.names[i].b == inst then return true end
        end
    end
    return false
end

local function donor(name, pending)
    local r = S.root
    if r.starter == 0 or r.fallback or not S.donors then return 0 end
    local list = S.donors[name]
    if list then
        for i = 1, #list do
            local d = list[i]
            local busy = donorInUse(d)
            if not busy then
                for k = 1, #pending do
                    if pending[k].a == d or pending[k].b == d then busy = true break end
                end
            end
            if not busy and nameFresh(d) == name then
                local p = d
                for _ = 1, 12 do
                    if p == 0 or p == r.starter then break end
                    p = parentOf(p)
                end
                if p == r.starter then return d end
            end
        end
    end
    if not S.donorRetry and S.inTick and not S.stopReq and os.clock() - S.donorsAt >= 3 then
        S.donorRetry = true
        buildDonors()
        local d = donor(name, pending)
        S.donorRetry = false
        return d
    end
    S.donorMissed = true
    return 0
end

local function recordSwap(a, b, out)
    local pa, pb = rp(a + O.name), rp(b + O.name)
    if not swapNames(a, b) then return false end
    out[#out + 1] = { a = a, b = b, pa = pa, pb = pb }
    return true
end

local function redirectName(folder, key, pick, toDefault, out, missed)
    if folder == 0 or key == pick then return false end
    local k, p = findChild(folder, key), findChild(folder, pick)
    if k ~= 0 and p ~= 0 then return recordSwap(k, p, out) end
    local want = p ~= 0 or (k ~= 0 and toDefault and findChild(folder, "Default") ~= 0)
    if not want then return false end
    local d = donor(p ~= 0 and key or pick, out)
    if d == 0 then
        missed[#missed + 1] = nameOf(folder)
        log("%s: no spare \"%s\" name left to lend, %s keeps its own here", nameOf(folder), p ~= 0 and key or pick, key)
        return false
    end
    return recordSwap(p ~= 0 and p or k, d, out)
end

local function isDefaultCodeFolder(folder, weapon, key)
    return folder ~= 0 and key == weapon and nameOf(folder) == weapon and findChild(folder, key) == 0
end

local function redirectCode(folder, weapon, key, pick, out, missed)
    if folder == 0 or key == pick then return false, false end
    if not isDefaultCodeFolder(folder, weapon, key) then
        local k, p = findChild(folder, key), findChild(folder, pick)
        if k ~= 0 and p == 0 and key ~= weapon then
            local d = donor(pick, out)
            if d == 0 then
                missed[#missed + 1] = nameOf(folder)
                log("%s: no spare \"%s\" name left to lend, %s keeps its own code", nameOf(folder), pick, key)
                return false, false
            end
            return recordSwap(k, d, out), false
        end
        return redirectName(folder, key, pick, false, out, missed), false
    end
    local p = findChild(folder, pick)
    if p == 0 then return false, false end
    if not isLoaded(p) then
        log("%s code is not loaded by the game yet; the default %s keeps its own code until it is", pick, weapon)
        return false, true
    end
    return recordSwap(folder, p, out), false
end

local function missingNeededPart(weapon, base, pick)
    if weapon == "Flare Gun" then
        if findChild(findChild(base, "ItemVisual"), "Shell") ~= 0 and findChild(findChild(pick, "ItemVisual"), "Shell") == 0 then
            return true
        end
    end
    return false
end

local function templates(weapon, skin)
    local si = S.skinIndex[skin]
    if not si then return 0, 0 end
    local base = findChild(S.root.weapons, weapon)
    local pick = findChild(findChild(S.root.viewmodels, si.folder), skin)
    local ap = S.applied[weapon]
    if ap and ap.skin == skin and ap.a ~= 0 and rp(ap.a + O.children) == ap.vb then
        base = ap.b
        pick = ap.a
    end
    return base, pick
end

local function missingNeededPartByName(weapon, skin)
    local base, pick = templates(weapon, skin)
    return base ~= 0 and pick ~= 0 and missingNeededPart(weapon, base, pick)
end

local UNNAMED = { MeshPart = true, Primary = true, Part = true, _charm_attachment_model = true }

local function modelFits(weapon, skin)
    if not S.skinIndex[skin] then return false end
    local base, pick = templates(weapon, skin)
    if base == 0 or pick == 0 then return false end
    if weapon == "Medkit" then
        local tops = children(base)
        for i = 1, #tops do
            if not UNNAMED[tops[i].name] and findChild(pick, tops[i].name) == 0 then return false end
        end
    end
    if missingNeededPart(weapon, base, pick) then return false end
    return skin ~= "Keynade"
end

function Core.restoreOverride(weapon)
    local ov = S.over[weapon]
    if not ov then return end
    Defs.restore(ov.writes)
    S.over[weapon] = nil
end

function Core.restoreSwaps(weapon)
    local ap = S.applied[weapon]
    if not ap then return end
    if ap.a ~= 0 and rp(ap.a + O.children) == ap.vb and rp(ap.b + O.children) == ap.va then
        swapContents(ap.a, ap.b)
    end
    for i = #ap.names, 1, -1 do
        local n = ap.names[i]
        if rp(n.a + O.name) == n.pb and rp(n.b + O.name) == n.pa then
            swapNames(n.a, n.b)
        end
        if rp(n.a + O.name) ~= n.pa or rp(n.b + O.name) ~= n.pb then
            log("%s: names not back after undo: %s / %s", weapon, nameFresh(n.a), nameFresh(n.b))
        end
    end
    S.applied[weapon] = nil
end

function Core.restore(weapon)
    Core.restoreOverride(weapon)
    Core.restoreSwaps(weapon)
end

function Core.restoreAll()
    local names = {}
    for w in pairs(S.applied) do names[#names + 1] = w end
    for w in pairs(S.over) do names[#names + 1] = w end
    for i = 1, #names do Core.restore(names[i]) end
    Cos.undoAll()
end

local function undoNames(list)
    for i = #list, 1, -1 do swapNames(list[i].a, list[i].b) end
end

function Core.apply(weapon, skinName)
    local info = S.skinIndex[skinName]
    if not info then
        setStatus(false, "%s is not loaded yet", skinName)
        return false
    end

    local base = ""
    local eq = S.equipped[weapon]
    if eq and eq ~= "" and S.skinIndex[eq] then base = eq end

    if base == skinName then
        Core.restoreSwaps(weapon)
        S.applied[weapon] = { weapon = weapon, skin = skinName, base = base, a = 0, b = 0, va = 0, vb = 0, names = {}, missed = {}, code = false, codeWait = false, codePrime = false, codeModule = 0 }
        setStatus(true, "%s is already equipped on %s", skinName, weapon)
        return true
    end

    local cur = S.applied[weapon]
    if cur and cur.skin == skinName and cur.base == base then return true end

    local kick = {}
    for w, ap in pairs(S.applied) do
        if ap.skin == skinName and w ~= weapon then kick[#kick + 1] = w end
    end
    for i = 1, #kick do Core.restoreSwaps(kick[i]) end
    Core.restoreSwaps(weapon)

    local r = S.root
    local wep
    if base == "" then
        wep = findChild(r.weapons, weapon)
    else
        wep = findChild(findChild(r.viewmodels, S.skinIndex[base].folder), base)
    end
    if wep == 0 then
        setStatus(false, "%s template not found", base == "" and weapon or base)
        return false
    end
    local skin = findChild(findChild(r.viewmodels, info.folder), skinName)
    if skin == 0 then
        setStatus(false, "%s is not loaded yet", skinName)
        return false
    end

    local rec = { weapon = weapon, skin = skinName, base = base, a = 0, b = 0, va = 0, vb = 0, names = {}, missed = {}, code = false, codeWait = false, codePrime = false, codeModule = 0 }
    local key = base == "" and weapon or base
    local folder = codeFolder(weapon)
    local codeModule = findChild(folder, skinName)
    local defaultFolder = isDefaultCodeFolder(folder, weapon, key)
    local keyModule = not defaultFolder and key ~= weapon and findChild(folder, key) ~= 0

    local okCode, wait = redirectCode(folder, weapon, key, skinName, rec.names, rec.missed)
    rec.codeWait = wait
    if okCode then
        rec.code = true
        log("%s code runs as %s", skinName, key)
    end
    if (codeModule ~= 0 or keyModule) and not rec.code and not (defaultFolder and rec.codeWait) then
        undoNames(rec.names)
        S.unsafe[weapon] = true
        log("%s -> %s: its code cannot run as %s, so nothing is applied (no half sets)", weapon, skinName, key)
        setStatus(false, "%s: its code cannot run as %s here - not applied (a half set can remove the weapon)", skinName, key)
        return false
    end
    S.unsafe[weapon] = nil
    rec.codePrime = base ~= "" and codeModule ~= 0 and not isLoaded(codeModule) and isDefaultCodeFolder(folder, weapon, weapon)
    if rec.codeWait or rec.codePrime then rec.codeModule = codeModule end

    local va = rp(wep + O.children)
    local vb = rp(skin + O.children)
    if not swapContents(wep, skin) then
        undoNames(rec.names)
        setStatus(false, "%s: the client refused the swap", skinName)
        return false
    end
    rec.a = wep
    rec.b = skin
    rec.va = va
    rec.vb = vb
    S.applied[weapon] = rec
    writeJournal()

    local effects = 0
    for i = 1, #EFFECT_FOLDERS do
        if redirectName(effectFolder(EFFECT_FOLDERS[i]), key, skinName, true, rec.names, rec.missed) then
            effects += 1
            log("%s: %s effects follow %s", EFFECT_FOLDERS[i], key, skinName)
        end
    end
    local missed = #rec.missed
    writeJournal()

    local via = base == "" and weapon or base
    if rec.codeWait then
        setStatus(true, "%s on the default %s - respawn to see it", skinName, weapon)
    elseif S.equipped[weapon] == nil then
        setStatus(true, "%s on %s - hold %s once, then re-equip", skinName, weapon, weapon)
    elseif missed > 0 then
        setStatus(true, "%s via %s (%d effect sets, %d kept as %s: no spare name) - respawn to see it", skinName, via, effects, missed, via)
    else
        setStatus(true, "%s via %s (%d effect sets) - respawn to see it", skinName, via, effects)
    end
    return true
end

function Core.checkSwaps()
    local stale = {}
    for w, ap in pairs(S.applied) do
        local what = nil
        if ap.a ~= 0 and (rp(ap.a + O.children) ~= ap.vb or rp(ap.b + O.children) ~= ap.va) then what = "model" end
        if not what then
            for i = 1, #ap.names do
                local n = ap.names[i]
                if rp(n.a + O.name) ~= n.pb or rp(n.b + O.name) ~= n.pa then what = "name" break end
            end
        end
        if what == "model" and (rp(ap.a + O.children) == 0 or rp(ap.b + O.children) == 0) then what = nil end
        if what then
            log("self-check: %s -> %s: a %s swap is no longer in place, redoing", w, ap.skin, what)
            stale[#stale + 1] = w
        end
    end
    for i = 1, #stale do
        Core.restoreSwaps(stale[i])
        S.retry[stale[i]] = nil
    end
    local loaded = {}
    for w, ap in pairs(S.applied) do
        if ap.codeWait and ap.codeModule ~= 0 and isLoaded(ap.codeModule) then loaded[#loaded + 1] = w end
    end
    for i = 1, #loaded do
        log("self-check: %s code is loaded now, redoing %s", S.applied[loaded[i]].skin, loaded[i])
        Core.restoreSwaps(loaded[i])
        S.retry[loaded[i]] = nil
    end
    for w, ap in pairs(S.applied) do
        if ap.codePrime and ap.codeModule ~= 0 and isLoaded(ap.codeModule) then
            ap.codePrime = false
            setStatus(true, "%s code is loaded - switch back to the default %s now (it stays loaded until you leave this server)", ap.skin, w)
        end
    end
    return #stale > 0 or #loaded > 0
end

local function defKey(weapon)
    local eq = S.equipped[weapon]
    if eq and eq ~= "" then return eq end
    return weapon
end

local SKIN_CODED = { Daggers = true, Crossbow = true, Chainsaw = true, RPG = true, Slingshot = true, Gunblade = true }

local function blocked(weapon, skin, force)
    local eq = defKey(weapon)
    local ap = S.applied[weapon]
    local swapped = ap and ap.skin == skin and ap.code
    if swapped or eq == skin then return false end
    local folder = codeFolder(weapon)
    local pick = findChild(folder, skin)
    if not SKIN_CODED[weapon] then
        if not CFG.allowMisfit and missingNeededPartByName(weapon, skin) and not (pick ~= 0 and isLoaded(pick)) then
            if force then
                setStatus(false, "%s can't go on the default %s: the default code waits for a part it doesn't have. It works over a %s skin you own once its code is loaded", skin, weapon, weapon)
            end
            return true
        end
        if pick == 0 or not isDefaultCodeFolder(folder, weapon, eq) or isLoaded(pick) or CFG.allowMisfit or modelFits(weapon, skin) then
            return false
        end
        if force then
            setStatus(false, "%s needs its code loaded first: equip an owned %s skin with it picked, hold it once, then go back to the default", skin, weapon)
        end
        return true
    end
    if pick == 0 or not isDefaultCodeFolder(folder, weapon, eq) or isLoaded(pick) then return false end
    if force then
        setStatus(false, "%s needs its code loaded first: equip an owned %s skin with %s picked, hold it once, then go back to the default %s", skin, weapon, skin, weapon)
    end
    return true
end

function Core.applyDefs(weapon, skin)
    local from = defKey(weapon)
    Core.restoreOverride(weapon)
    if from == skin then
        S.over[weapon] = { skin = skin, from = from, writes = {}, verifiedAt = os.clock() }
        return true, false
    end
    setStatus(true, "loading %s animations and sounds (the menu pauses for a few seconds)...", skin)
    S.uiDirty = true
    task.wait(0.05)
    local writes, why = Defs.redirect(from, skin)
    if not writes then
        setStatus(false, "%s: %s", skin, why)
        log("definition redirect %s -> %s failed: %s", from, skin, why)
        return false, why == "definitions not loaded yet"
    end
    log("definition redirect %s -> %s (%d entries)", from, skin, #writes)
    S.over[weapon] = { skin = skin, from = from, writes = writes, verifiedAt = os.clock() }
    writeJournal()
    setStatus(true, "%s is on %s with its animations and sounds - respawn to see it", skin, weapon)
    return true, false
end

function Core.reconcile(force)
    local changed = force
    local desired = {}
    for w, s in pairs(S.desired) do desired[w] = s end

    local drop = {}
    for w, ap in pairs(S.applied) do
        if desired[w] ~= ap.skin then drop[w] = true end
    end
    for w, ov in pairs(S.over) do
        if desired[w] ~= ov.skin then drop[w] = true end
    end
    for w in pairs(drop) do
        Core.restore(w)
        changed = true
    end

    if S.root.starter ~= 0 and not S.root.fallback and next(desired) then
        if not S.donors or (S.donorMissed and os.clock() - S.donorsAt >= 3) then buildDonors() end
        if S.stopReq then return end
    end

    local now = os.clock()
    for w, skin in pairs(desired) do
        if blocked(w, skin, force) then
            if S.applied[w] or S.over[w] then
                Core.restore(w)
                changed = true
            end
        elseif not S.applied[w] then
            local r = S.retry[w]
            if not r then
                r = { attempts = 0, next = now }
                S.retry[w] = r
            end
            if force or (r.attempts < 10 and now >= r.next) then
                if Core.apply(w, skin) then
                    S.retry[w] = { attempts = 0, next = now }
                else
                    r.attempts += 1
                    r.next = now + 1.5
                end
                if S.unsafe[w] and S.retry[w] then S.retry[w].attempts = 10 end
                changed = true
            end
        end
    end

    for w, skin in pairs(desired) do
        if S.stopReq then break end
        if not blocked(w, skin, false) then
            local ap = S.applied[w]
            if not ap or ap.skin ~= skin then
                if S.over[w] then
                    Core.restoreOverride(w)
                    changed = true
                end
            else
                local ov = S.over[w]
                local on = ov ~= nil and ov.skin == skin and ov.from == defKey(w) and Defs.stillApplied(ov.writes)
                if on and ov.stale then on = false end
                if not on then
                    local fails = S.defFails[w] or 0
                    local due = S.defRetry[w] or now
                    if (force and fails == 0) or now >= due then
                        local ok, soon = Core.applyDefs(w, skin)
                        if ok then
                            S.defFails[w] = 0
                            S.defRetry[w] = now
                        else
                            S.defFails[w] = fails + 1
                            S.defRetry[w] = os.clock() + (fails >= 2 and 120 or (soon and 10 or 30))
                        end
                        changed = true
                    end
                end
            end
        end
    end

    if changed then
        writeJournal()
        S.uiDirty = true
    end
end

function Core.reset(why)
    local r = S.root
    if r and r.datamodel ~= 0 and r.datamodel == (game.Address or 0) then
        for _, ap in pairs(S.applied) do
            if ap.a ~= 0 and rp(ap.a + O.children) == ap.vb and rp(ap.b + O.children) == ap.va then
                swapContents(ap.a, ap.b)
            end
            for i = #ap.names, 1, -1 do
                local n = ap.names[i]
                if rp(n.a + O.name) == n.pb and rp(n.b + O.name) == n.pa then swapNames(n.a, n.b) end
            end
        end
    end
    if r and r.datamodel ~= 0 and r.datamodel == (game.Address or 0) then
        Cos.undoAll()
    else
        S.cos.applied = { charm = {}, finisher = {} }
    end
    S.cos.cache = {}
    S.cos.retry = {}
    S.applied = {}
    S.retry = {}
    S.folders = {}
    S.fpB, S.fpE = 0, 0
    S.defRetry = {}
    S.defFails = {}
    S.donors = nil
    S.root = nil
    S.offsetsOk = false
    nameCache = {}
    writeJournal()
    S.uiDirty = true
    log("asset root reset (%s)", why)
end

function Cos.folders(kind)
    if kind == "charm" then
        local r = S.root
        return findChild(r.assets, "Charms"), findChild(findChild(r.scripts, "Modules"), "Charms")
    end
    local rs = game:GetService("ReplicatedStorage")
    return findChild(findChild(rs and rs.Address or 0, "Modules"), "Finishers"), 0
end

function Cos.scan()
    for _, kind in ipairs({ "charm", "finisher" }) do
        local folder = Cos.folders(kind)
        local h = readVec(folder)
        local c = S.cos.cache[kind]
        if h and not (c and c.b == h.b and c.e == h.e) then
            local names = {}
            local list = children(folder)
            for i = 1, #list do names[#names + 1] = list[i].name end
            table.sort(names)
            S.cos.cache[kind] = { b = h.b, e = h.e }
            S.cos.lists[kind] = names
            S.uiDirty = true
            log("%d %ss found", #names, kind)
            breathe()
        end
    end
end

function Cos.inPlace(rec)
    if rec.ka and (rp(rec.a + O.children) ~= rec.kb or rp(rec.b + O.children) ~= rec.ka) then return false end
    if rec.na and (rp(rec.ma + O.name) ~= rec.nb or rp(rec.mb + O.name) ~= rec.na) then return false end
    return true
end

function Cos.undo(kind, from)
    local rec = S.cos.applied[kind][from]
    if not rec then return end
    if rec.ka then undoKids(rec.a, rec.b, rec.ka, rec.kb, rec.ea, rec.eb) end
    if rec.na and rp(rec.ma + O.name) == rec.nb and rp(rec.mb + O.name) == rec.na then
        swapNames(rec.ma, rec.mb)
    end
    S.cos.applied[kind][from] = nil
end

function Cos.undoAll()
    for kind, set in pairs(S.cos.applied) do
        local names = {}
        for from in pairs(set) do names[#names + 1] = from end
        for i = 1, #names do Cos.undo(kind, names[i]) end
    end
end

function Cos.busy(kind, from, to)
    for f, rec in pairs(S.cos.applied[kind]) do
        if f ~= from and (f == to or rec.to == from or rec.to == to) then return true end
    end
    return false
end

function Cos.apply(kind, from, to)
    local folder, mods = Cos.folders(kind)
    if folder == 0 then return false, "the " .. kind .. " folder is not loaded yet" end
    local a, b = findChild(folder, from), findChild(folder, to)
    if a == 0 or b == 0 then return false, (a == 0 and from or to) .. " is not loaded yet" end
    local rec = { to = to }
    if kind == "finisher" then
        local na, nb = rp(a + O.name), rp(b + O.name)
        if not swapNames(a, b) then return false, "the client refused the swap" end
        rec.ma, rec.mb, rec.na, rec.nb = a, b, na, nb
    else
        if mods ~= 0 then
            local ma, mb = findChild(mods, from), findChild(mods, to)
            if ma ~= 0 and mb ~= 0 then
                local na, nb = rp(ma + O.name), rp(mb + O.name)
                if swapNames(ma, mb) then
                    rec.ma, rec.mb, rec.na, rec.nb = ma, mb, na, nb
                end
            end
        end
        local k = swapKids(a, b)
        if not k then
            if rec.na then swapNames(rec.ma, rec.mb) end
            return false, "the client refused the swap"
        end
        rec.a, rec.b, rec.ka, rec.kb, rec.ea, rec.eb = k.a, k.b, k.ka, k.kb, k.ea, k.eb
    end
    S.cos.applied[kind][from] = rec
    return true
end

function Cos.reconcile(force)
    local changed = false
    local now = os.clock()
    for _, kind in ipairs({ "charm", "finisher" }) do
        local desired = S.cos.desired[kind]
        local applied = S.cos.applied[kind]
        local drop = {}
        for from, rec in pairs(applied) do
            if desired[from] ~= rec.to or not Cos.inPlace(rec) then drop[#drop + 1] = from end
        end
        for i = 1, #drop do
            Cos.undo(kind, drop[i])
            if desired[drop[i]] == nil then setStatus(true, "%s restored", drop[i]) end
            changed = true
        end
        for from, to in pairs(desired) do
            local key = kind .. "\t" .. from
            if not applied[from] and (force or now >= (S.cos.retry[key] or 0)) then
                if Cos.busy(kind, from, to) then
                    S.cos.retry[key] = now + 2
                    if force then setStatus(false, "%s or %s is already part of another %s swap - clear that one first", from, to, kind) end
                else
                    local ok, why = Cos.apply(kind, from, to)
                    if ok then
                        changed = true
                        S.cos.retry[key] = nil
                        if kind == "charm" then
                            setStatus(true, "%s now shows as %s - respawn to see it", from, to)
                        else
                            setStatus(true, "%s now plays as %s on your next elimination", from, to)
                        end
                    else
                        S.cos.retry[key] = now + 2
                        if force then setStatus(false, "%s -> %s: %s", from, to, tostring(why)) end
                    end
                end
            end
        end
    end
    if changed then S.uiDirty = true end
    return changed
end

local strCache = {}
local strCacheAt = os.clock()

local function tstr(p)
    if not okp(p) then return nil end
    local c = strCache[p]
    if c then return c end
    local len = ru32(p + L.strLen)
    if len == 0 or len > 64 then return nil end
    local s = bytes(p + L.strText, len)
    strCache[p] = s
    return s
end

local function tfind(t, key)
    if not okp(t) then return nil end
    local lsz = tlsz(t)
    if not lsz or lsz > 10 then return nil end
    local node = rp(t + L.tNode)
    if not okp(node) then return nil end
    for i = 0, 2 ^ lsz - 1 do
        local n = node + i * 32
        local kp = rp(n + 16)
        if okp(kp) then
            local ktt = rb(n + 28) % 16
            if gctt(kp) == ktt and tstr(kp) == key then
                return n, rp(n), rb(n + 12) % 16, ktt
            end
        end
    end
    return nil
end

local function tfindString(t, key)
    local n, v, vtt, ktt = tfind(t, key)
    if not n or vtt ~= ktt or not okp(v) or gctt(v) ~= vtt then return nil end
    return tstr(v)
end

local function tfindTable(t, key)
    local n, v, vtt, ktt = tfind(t, key)
    if not n or vtt == ktt or not okp(v) or gctt(v) ~= vtt or gctt(v) ~= gctt(t) then return nil end
    return v
end

local function keysOf(t)
    local lsz = tlsz(t)
    local node = rp(t + L.tNode)
    local names = {}
    if lsz and lsz <= 10 and okp(node) then
        for i = 0, 2 ^ lsz - 1 do
            local kp = rp(node + i * 32 + 16)
            if okp(kp) and gctt(kp) == rb(node + i * 32 + 28) % 16 then
                local s = tstr(kp)
                if s then names[#names + 1] = s end
                if #names >= 24 then break end
            end
        end
    end
    return table.concat(names, ",")
end

function Defs.slots(name)
    local out = {}
    local ok, hits = pcall(getgc, name)
    if not ok or type(hits) ~= "table" then return out end
    local seen = {}
    for i = 1, #hits do
        local h = hits[i]
        local node = type(h) == "table" and h.addr or nil
        if type(node) == "number" and okp(node) and node % 8 == 0 and not seen[node] then
            seen[node] = true
            local kp = rp(node + 16)
            local ktt = rb(node + 28) % 16
            if okp(kp) and gctt(kp) == ktt and tstr(kp) == name then
                local val = rp(node)
                local vtt = rb(node + 12) % 16
                if okp(val) and vtt ~= ktt and gctt(val) == vtt and tfind(val, "Image") then
                    local kind = 1
                    if tfind(val, "Animations") then kind += 2 end
                    if tfind(val, "Rarity") then kind += 4 end
                    out[#out + 1] = { slot = node, value = val, kind = kind, vtt = vtt }
                end
            end
        end
    end
    return out
end

local nodeOk = {}
local nodeOkAt = os.clock()

function Defs.sameArray(a, b)
    local lo, hi = math.min(a, b), math.max(a, b)
    local n = (hi - lo) / 32
    if n > 8192 then return true end
    local now = os.clock()
    if now - nodeOkAt > 8 then
        nodeOk = {}
        nodeOkAt = now
    end
    local ktt = rb(a + 28) % 16
    for i = 1, n - 1 do
        local node = lo + i * 32
        if nodeOk[node] ~= ktt then
            local kt = rb(node + 28) % 16
            if kt ~= 0 then
                local kp = rp(node + 16)
                if kt ~= ktt or not okp(kp) or gctt(kp) ~= ktt then return false end
            end
            nodeOk[node] = ktt
        end
    end
    return true
end

function Defs.fastSlots(name)
    local e = S.defIndex and S.defIndex[name]
    if not e then return nil end
    local node = e.slot
    if not okp(node) or rp(node) ~= e.value or rb(node + 12) % 16 ~= e.vtt then return nil end
    local kp = rp(node + 16)
    local ktt = rb(node + 28) % 16
    if not okp(kp) or gctt(kp) ~= ktt or tstr(kp) ~= name then return nil end
    local val = e.value
    if not okp(val) or ktt == e.vtt or gctt(val) ~= e.vtt or not tfind(val, "Image") then return nil end
    local kind = 1
    if tfind(val, "Animations") then kind += 2 end
    if tfind(val, "Rarity") then kind += 4 end
    return { { slot = node, value = val, kind = kind, vtt = e.vtt } }
end

function Defs.pair(fs, ts)
    local writes = {}
    local used = {}
    for i = 1, #fs do
        local f = fs[i]
        if not used[f.slot] then
            local best, bestD = nil, math.huge
            for k = 1, #ts do
                local d = ts[k]
                if d.kind == f.kind and d.vtt == f.vtt and not used[d.slot] then
                    local dist = math.abs(d.slot - f.slot)
                    if dist % 32 == 0 and dist <= 32 * 65536 and dist < bestD then
                        bestD = dist
                        best = d
                    end
                end
            end
            if best and not Defs.sameArray(f.slot, best.slot) then best = nil end
            if best and best.value ~= f.value and rp(f.slot) == f.value and rp(best.slot) == best.value
                and rb(f.slot + 12) % 16 == f.vtt and rb(best.slot + 12) % 16 == best.vtt then
                used[f.slot] = true
                used[best.slot] = true
                wp(f.slot, best.value)
                wp(best.slot, f.value)
                writes[#writes + 1] = { slot = f.slot, orig = f.value, value = best.value }
                writes[#writes + 1] = { slot = best.slot, orig = best.value, value = f.value }
            end
        end
    end
    return writes
end

function Defs.indexAround(ref, wanted, lens, idx, seen)
    local ktt = rb(ref + 28) % 16
    local vtt = rb(ref + 12) % 16
    local function visit(n)
        seen[n] = true
        local kt = rb(n + 28) % 16
        local vt = rb(n + 12) % 16
        if kt == 0 or vt == 0 then return 0 end
        local kp = rp(n + 16)
        if kt ~= ktt or vt ~= vtt or not okp(kp) or gctt(kp) ~= ktt then return -1 end
        local val = rp(n)
        if not okp(val) or gctt(val) ~= vt then return -1 end
        if lens[math.floor(rp(kp + 0x10) / 4294967296)] then
            local name = tstr(kp)
            if name and wanted[name] and not idx[name] then
                idx[name] = { slot = n, value = val, vtt = vt }
            end
        end
        return 1
    end
    for dir = -1, 1, 2 do
        local empty = 0
        for i = (dir == 1 and 0 or 1), 8192 do
            local r = visit(ref + dir * i * 32)
            if r < 0 then break end
            if r == 0 then
                empty += 1
                if empty > 64 then break end
            else
                empty = 0
            end
            if i % 64 == 0 then breathe() end
        end
    end
end

function Defs.remember(from, to, writes)
    S.defIndex = S.defIndex or {}
    S.defIndex[from] = { slot = writes[1].slot, value = writes[1].orig, vtt = rb(writes[1].slot + 12) % 16 }
    S.defIndex[to] = { slot = writes[2].slot, value = writes[2].orig, vtt = rb(writes[2].slot + 12) % 16 }
end

function Defs.preload(a, b, extraFrom, extraTo)
    S.defRefs = { a, b }
    local wanted, lens, total = {}, {}, 0
    local function want(nm)
        if nm and not S.defIndex[nm] and not wanted[nm] then
            wanted[nm] = true
            lens[#nm] = true
            total += 1
        end
    end
    for w, skin in pairs(S.desired) do
        want(w)
        want(skin)
    end
    want(extraFrom)
    want(extraTo)
    if total == 0 then return end
    local t0 = os.clock()
    local seen = {}
    Defs.indexAround(a, wanted, lens, S.defIndex, seen)
    if not seen[b] then Defs.indexAround(b, wanted, lens, S.defIndex, seen) end
    local found = 0
    for nm in pairs(wanted) do
        if S.defIndex[nm] then found += 1 end
    end
    log("definition index preloaded: %d of %d names in %.2fs", found, total, os.clock() - t0)
end

function Defs.redirect(from, to)
    strCache = {}
    local t0 = os.clock()
    if S.defIndex then
        local qf = Defs.fastSlots(from)
        local qt = qf and Defs.fastSlots(to)
        if (not qf or not qt) and S.defRefs and (not S.defIndex[from] or not S.defIndex[to]) then
            Defs.preload(S.defRefs[1], S.defRefs[2], from, to)
            qf = Defs.fastSlots(from)
            qt = qf and Defs.fastSlots(to)
        end
        if qf and qt then
            local quick = Defs.pair(qf, qt)
            if #quick > 0 then
                log("definition timing %s -> %s: indexed, %.2fs", from, to, os.clock() - t0)
                return quick
            end
        end
    end
    local fs = Defs.slots(from)
    local t1 = os.clock()
    task.wait(0.05)
    if S.stopReq then return nil, "stopped" end
    local t2 = os.clock()
    local ts = Defs.slots(to)
    local t3 = os.clock()
    if #fs == 0 or #ts == 0 then
        log("definition slots found: %s=%d %s=%d", from, #fs, to, #ts)
        return nil, "definitions not loaded yet"
    end
    local writes = Defs.pair(fs, ts)
    log("definition timing %s -> %s: slots(from) %.2fs, slots(to) %.2fs, match %.2fs", from, to, t1 - t0, t3 - t2, os.clock() - t3)
    if #writes == 0 then return nil, "no definitions to redirect from " .. from .. " to " .. to end
    if #writes == 2 then
        Defs.remember(from, to, writes)
        if not S.defPreloaded then
            S.defPreloaded = true
            Defs.preload(writes[1].slot, writes[2].slot)
        end
    end
    return writes
end

function Defs.stillApplied(writes)
    for i = 1, #writes do
        if rp(writes[i].slot) ~= writes[i].value then return false end
    end
    return true
end

function Defs.restore(writes)
    for i = #writes, 1, -1 do
        local w = writes[i]
        if rp(w.slot) == w.value then wp(w.slot, w.orig) end
    end
end

function Defs.rebuilt(ov)
    strCache = {}
    local mine = {}
    for i = 1, #ov.writes do mine[ov.writes[i].slot] = true end
    local slots = Defs.slots(ov.from)
    for i = 1, #slots do
        if slots[i].kind % 4 >= 2 and not mine[slots[i].slot] then return true end
    end
    return false
end

function Defs.harvestOwners(seed)
    strCache = {}
    local slots = Defs.slots(seed)
    local start = nil
    for i = 1, #slots do
        if slots[i].kind >= 4 then start = slots[i] end
    end
    if not start then
        log("harvest: no skin definition slot for %s (%d candidates)", seed, #slots)
        return 0
    end
    local ktt = rb(start.slot + 28) % 16
    local count = 0
    local function visit(n)
        local kp = rp(n + 16)
        local kt = rb(n + 28) % 16
        local vt = rb(n + 12) % 16
        if kt == 0 or vt == 0 then return 0 end
        if kt ~= ktt or not okp(kp) or gctt(kp) ~= ktt then return -1 end
        local val = rp(n)
        if vt ~= start.vtt or not okp(val) or gctt(val) ~= vt then return -1 end
        local name = tstr(kp)
        if name then
            local item = tfindString(val, "ItemName")
            if item then
                S.learned[name] = item
                count += 1
            end
        end
        return 1
    end
    for dir = -1, 1, 2 do
        local empty = 0
        for i = (dir == 1 and 0 or 1), 8192 do
            local r = visit(start.slot + dir * i * 32)
            if r < 0 then break end
            if r == 0 then
                empty += 1
                if empty > 64 then break end
            else
                empty = 0
            end
            if i % 64 == 0 then breathe() end
        end
    end
    if count == 0 then log("harvest: %s definition keys: %s", seed, keysOf(start.value)) end
    return count
end

local Inv = { list = 0, searchedAt = -1000, wait = 30, suspect = false, ok = false, entries = {} }

local function readEntries()
    local list = Inv.list
    if not okp(list) then return nil end
    local n = ru32(list + L.tSizeArr)
    local arr = rp(list + L.tArr)
    if n == 0 or n > 512 or not okp(arr) then return nil end
    local tt = gctt(list)
    local out = {}
    for i = 0, n - 1 do
        local c = arr + i * 16
        if rb(c + 12) % 16 == tt then
            local entry = rp(c)
            if not okp(entry) or gctt(entry) ~= tt then return nil end
            local weapon = tfindString(entry, "Name")
            if not weapon then return nil end
            local e = { weapon = weapon, skin = "" }
            local skin = tfindTable(entry, "Skin")
            if skin then e.skin = tfindString(skin, "Name") or "" end
            out[#out + 1] = e
        end
    end
    if #out == 0 then return nil end
    return out
end

local function findInventory()
    Inv.list = 0
    strCache = {}
    local ok, hits = pcall(getgc, "WeaponInventory")
    if not ok or type(hits) ~= "table" then return false end
    for i = 1, #hits do
        local h = hits[i]
        local node = type(h) == "table" and h.addr or nil
        if type(node) == "number" and okp(node) then
            local kp = rp(node + 16)
            local val = rp(node)
            local vtt = rb(node + 12) % 16
            if okp(kp) and tstr(kp) == "WeaponInventory" and okp(val) and gctt(val) == vtt and vtt ~= rb(node + 28) % 16 then
                Inv.list = val
                if readEntries() then return true end
            end
        end
    end
    Inv.list = 0
    log("inventory search: %d WeaponInventory candidates, none readable", #hits)
    return false
end

local function readInventory(allowSearch)
    local entries = readEntries()
    local since = os.clock() - Inv.searchedAt
    if allowSearch and ((not entries and since >= Inv.wait) or (Inv.suspect and since >= 15)) then
        Inv.searchedAt = os.clock()
        Inv.suspect = false
        if findInventory() then
            entries = readEntries()
            Inv.wait = 30
        else
            entries = nil
            Inv.wait = math.min(Inv.wait * 2, 300)
        end
    end
    Inv.ok = entries ~= nil
    Inv.entries = entries or {}
    return Inv.ok
end

local function setEquipped(weapon, cosmetic, changed, source)
    if S.equipped[weapon] == cosmetic then return end
    S.equipped[weapon] = cosmetic
    changed[#changed + 1] = weapon
    S.uiDirty = true
    log("%s has %s equipped (%s)", weapon, cosmetic == "" and "the default" or cosmetic, source)
end

local function observeInventory(changed)
    local wset = {}
    for i = 1, #S.weapons do wset[S.weapons[i]] = true end
    local inv = {}
    for i = 1, #Inv.entries do
        local e = Inv.entries[i]
        if wset[e.weapon] then
            inv[e.weapon] = true
            local cosmetic = e.skin
            if cosmetic == e.weapon then cosmetic = "" end
            setEquipped(e.weapon, cosmetic, changed, "inventory")
        end
    end
    S.invWeapons = inv
end

local function observeHeld(changed)
    local ws = game:GetService("Workspace")
    local fp = findChild(findChild(ws and ws.Address or 0, "ViewModels"), "FirstPerson")
    local h = readVec(fp)
    if not h then return end
    if h.b == S.fpB and h.e == S.fpE then return end
    S.fpB, S.fpE = h.b, h.e
    local wset = {}
    for i = 1, #S.weapons do wset[S.weapons[i]] = true end
    local list = children(fp)
    for i = 1, #list do
        local name = list[i].name
        local a = string.find(name, " - ", 1, true)
        if a then
            local b = string.find(name, " - ", a + 3, true)
            local weapon = b and string.sub(name, a + 3, b - 1) or string.sub(name, a + 3)
            if wset[weapon] then
                local cosmetic = b and string.sub(name, b + 3) or ""
                if cosmetic == weapon then cosmetic = "" end
                if not S.invWeapons[weapon] then
                    setEquipped(weapon, cosmetic, changed, "held")
                elseif S.equipped[weapon] ~= cosmetic and S.desired[weapon] ~= cosmetic then
                    Inv.suspect = true
                end
            end
        end
    end
end

local function finalize()
    if S.dead then return end
    S.dead = true
    S.running = false
    pcall(Core.restoreAll)
    pcall(writeJournal)
    for i = 1, #UI.items do
        pcall(function() UI.items[i].d:Remove() end)
    end
    UI.items = {}
    log("stopped: everything restored")
end

local T = { checkAt = 0, invAt = 0, swapsAt = 0, recAt = 0 }

local function timed(label, fn, ...)
    local t0 = os.clock()
    local a, b = fn(...)
    local dt = os.clock() - t0
    if dt > 0.3 then log("slow: %s took %.2fs", label, dt) end
    return a, b
end

local function settled()
    for w, skin in pairs(S.desired) do
        local ap, ov = S.applied[w], S.over[w]
        if not ap or ap.skin ~= skin or not ov or ov.skin ~= skin or ov.stale then return false end
    end
    for _, kind in ipairs({ "charm", "finisher" }) do
        for from, to in pairs(S.cos.desired[kind]) do
            local rec = S.cos.applied[kind][from]
            if not rec or rec.to ~= to then return false end
        end
    end
    return true
end

local function tick()
    local work = S.queue
    S.queue = {}
    if S.desiredChanged then S.picksPending = true end
    S.desiredChanged = false
    local desiredChanged = S.picksPending

    local dm = game.Address or 0
    if not okp(dm) then
        if rootValid(S.root) then Core.reset("no datamodel") end
        return
    end
    if not S.journalChecked then
        S.journalChecked = true
        undoJournal()
    end
    if dm ~= S.world then
        if S.world ~= 0 then
            S.over = {}
            S.defRetry = {}
            S.defFails = {}
            Inv.list = 0
            Inv.searchedAt = -1000
            Inv.wait = 30
            S.ownersTried = false
            S.defIndex = nil
            S.defPreloaded = nil
            S.defRefs = nil
            S.ownerTries = 0
            S.ownersRetryAt = nil
            strCache = {}
            writeJournal()
            S.picksPending = true
            desiredChanged = true
            log("new game world: applying the picks again")
        end
        S.world = dm
    end

    local now = os.clock()
    if now - nameCacheAt > 3 then
        nameCache = {}
        nameCacheAt = now
    end
    if now - strCacheAt > 5 then
        strCache = {}
        strCacheAt = now
    end

    if #work > 0 or desiredChanged or now - T.checkAt >= 0.5 then
        T.checkAt = now
        if not stillValid(S.root) then
            if rootValid(S.root) then Core.reset("viewmodels rebuilt") end
            S.root = resolve()
            if rootValid(S.root) then
                local ok, what = validateOffsets(S.root)
                S.offsetsOk = ok
                if ok then
                    S.loadedOk = deriveLoaded(S.root)
                    if not S.loadedOk then log("module-loaded field not found: skins with their own code wait") end
                    Core.scan()
                    log("asset root %x", S.root.assets)
                else
                    log("offset check failed: %s", tostring(what))
                end
            else
                S.root = nil
                setStatus(false, "Join a match to apply picks.")
            end
        elseif UI.open and now - (S.scanAt or 0) >= 3 then
            Core.scan()
        end
    end

    if not rootValid(S.root) then
        if #work > 0 then setStatus(false, "Join a match first.") end
        return
    end
    if (not S.offsetsOk or not S.loadedOk) and now - (T.validAt or 0) >= 3 then
        T.validAt = now
        if not S.offsetsOk then
            local ok, what = validateOffsets(S.root)
            S.offsetsOk = ok
            S.offsetFails = ok and 0 or (S.offsetFails or 0) + 1
            if ok then
                Core.scan()
            else
                log("offset check failed: %s", tostring(what))
            end
        end
        if S.offsetsOk and not S.loadedOk then S.loadedOk = deriveLoaded(S.root) end
    end
    if not S.offsetsOk then
        if (S.offsetFails or 0) >= 2 then
            setStatus(false, "The offsets do not match this Roblox build - nothing is written. Update the offsets at the top of the script.")
        end
        return
    end

    if S.ownersRetryAt and now >= S.ownersRetryAt then
        S.ownersRetryAt = nil
        S.ownersTried = false
    end
    if not S.ownersTried and #S.skins > 0 then
        S.ownersTried = true
        local seed, any, unknown = nil, nil, 0
        for i = 1, #S.skins do
            local si = S.skins[i]
            any = any or si.name
            if si.weapon ~= "" then
                seed = seed or si.name
            elseif S.learned[si.name] == nil then
                unknown += 1
            end
        end
        seed = seed or any
        local first = S.status == "starting"
        if unknown > 0 and seed then
            if unknown > 0 then setStatus(true, "reading the game's skin list (%d skins, a few seconds)...", unknown) end
            task.wait(0.05)
            local n = Defs.harvestOwners(seed)
            log("skin list read from %s: %d entries", seed, n)
            if n > 0 then
                if unknown > 0 then
                    for i = 1, #S.skins do
                        local si = S.skins[i]
                        if si.weapon == "" and S.learned[si.name] == nil then S.learned[si.name] = "?" end
                    end
                    S.skins = {}
                    Core.scan()
                end
            else
                S.ownerTries = (S.ownerTries or 0) + 1
                S.ownersRetryAt = os.clock() + (S.ownerTries < 10 and 15 or 60)
            end
            first = true
        end
        if first then setStatus(true, "%d weapons, %d skins - pick a weapon, then a skin", #S.weapons, #S.skins) end
    end

    local force = false
    local changed = {}
    local calm = settled()
    if now - T.invAt >= (calm and 1.5 or 0.5) then
        T.invAt = now
        local want = S.enabled and next(S.desired) ~= nil
        if timed("inventory read", readInventory, want) then observeInventory(changed) else S.invWeapons = {} end
    end
    observeHeld(changed)
    for i = 1, #changed do
        local w = changed[i]
        S.defFails[w] = nil
        if S.over[w] then force = true end
        if S.unsafe[w] then
            S.unsafe[w] = nil
            S.retry[w] = nil
            force = true
        end
        local ap = S.applied[w]
        if ap and ap.base ~= S.equipped[w] then
            Core.restoreSwaps(w)
            S.retry[w] = nil
            force = true
            setStatus(true, "%s loadout changed - picks moved over, respawn to see them", w)
        end
    end
    if #changed > 0 and next(S.over) then
        S.verifyAt = now + 1.5
        S.verifySet = S.verifySet or {}
        for i = 1, #changed do S.verifySet[changed[i]] = true end
    end

    for i = 1, #work do
        local q = work[i]
        if q.cmd == "apply" then
            S.retry[q.weapon] = nil
            S.defRetry[q.weapon] = nil
            S.defFails[q.weapon] = nil
            if not S.skinIndex[q.skin] then Core.scan() end
            force = true
        elseif q.cmd == "restore" then
            Core.restore(q.weapon)
            writeJournal()
            setStatus(true, "%s restored", q.weapon)
        elseif q.cmd == "restoreall" then
            Core.restoreAll()
            writeJournal()
            setStatus(true, "all weapons restored")
        end
    end

    if not S.enabled then
        if S.wasEnabled or next(S.applied) or next(S.over) or next(S.cos.applied.charm) or next(S.cos.applied.finisher) then
            Core.restoreAll()
            writeJournal()
            setStatus(true, "off - weapons restored")
        end
        S.wasEnabled = false
        return
    end

    if S.root.fallback then
        local picks = 0
        for _ in pairs(S.desired) do picks += 1 end
        if picks > 0 then setStatus(true, "waiting for your scripts to load before applying %d pick(s)", picks) end
        return
    end

    if not S.wasEnabled then
        force = true
        S.retry = {}
    end
    S.wasEnabled = true

    if now - T.swapsAt >= 2 then
        T.swapsAt = now
        if Core.checkSwaps() then force = true end
    end

    if S.verifyAt and now >= S.verifyAt then
        S.verifyAt = nil
        local vset = S.verifySet or {}
        S.verifySet = {}
        local vt0 = os.clock()
        for w, ov in pairs(S.over) do
            if vset[w] and #ov.writes > 0 and os.clock() - (ov.verifiedAt or 0) > 8 then
                if Defs.rebuilt(ov) then
                    ov.stale = true
                    S.defFails[w] = 0
                    S.defRetry[w] = now
                    log("%s: definitions were rebuilt, redoing", w)
                end
                ov.verifiedAt = os.clock()
                task.wait(0.05)
                if S.stopReq then return end
            end
        end
        if os.clock() - vt0 > 0.3 then log("slow: definition verify took %.2fs", os.clock() - vt0) end
    end

    if S.catalogGrew then
        S.catalogGrew = false
        if not S.ownersRetryAt then S.ownersTried = false end
        S.retry = {}
        S.defRetry = {}
        S.defFails = {}
    end

    if force or desiredChanged or now - T.recAt >= (calm and 2 or 0.5) then
        T.recAt = now
        if now - (T.cosAt or 0) >= 3 then
            T.cosAt = now
            timed("cosmetics scan", Cos.scan)
        end
        if timed("cosmetics reconcile", Cos.reconcile, force or desiredChanged) then writeJournal() end
        timed("reconcile", Core.reconcile, force or desiredChanged)
        S.picksPending = false
    end
end

local function pick(weapon, name)
    if not weapon then return end
    if name == nil or name == "(default)" or S.desired[weapon] == name then
        if S.desired[weapon] == nil then return end
        S.desired[weapon] = nil
        S.queue[#S.queue + 1] = { cmd = "restore", weapon = weapon }
    else
        S.desired[weapon] = name
        S.queue[#S.queue + 1] = { cmd = "apply", weapon = weapon, skin = name }
    end
    S.desiredChanged = true
    S.uiDirty = true
    savePicks()
end

local function pickCos(kind, from, to)
    local set = S.cos.desired[kind]
    if not from or not set then return end
    if to == nil or to == "(default)" or to == from or set[from] == to then
        if set[from] == nil then return end
        set[from] = nil
    else
        set[from] = to
        S.cos.retry[kind .. "\t" .. from] = nil
    end
    S.desiredChanged = true
    S.uiDirty = true
    saveCos()
end

local function uiKind()
    if UI.cat == "Charms" then return "charm" end
    if UI.cat == "Finishers" then return "finisher" end
    return nil
end

local function choose(sel, s, keep)
    local kind = uiKind()
    if kind then
        if keep and S.cos.desired[kind][sel] == s then return end
        pickCos(kind, sel, s)
    else
        if keep and S.desired[sel] == s then return end
        pick(sel, s)
    end
end

local function clearAll()
    S.cos.desired = { charm = {}, finisher = {} }
    saveCos()
    S.desired = {}
    S.queue[#S.queue + 1] = { cmd = "restoreall" }
    S.desiredChanged = true
    S.uiDirty = true
    savePicks()
end

-- extras: favorites and search (drawn in the script's own panel)
local X = { favs = {}, query = "", favOnly = false, focus = false }
local SEARCH_MAX = 22

function X.saveFavs()
    local t = {}
    for s in pairs(X.favs) do t[#t + 1] = s end
    table.sort(t)
    pcall(writefile, CFG.dir .. "/favorites.txt", table.concat(t, "\n"))
end

function X.loadAll()
    if not isfile(CFG.dir .. "/favorites.txt") then return end
    local ok, text = pcall(readfile, CFG.dir .. "/favorites.txt")
    if not ok or type(text) ~= "string" then return end
    for line in string.gmatch(text, "[^\r\n]+") do X.favs[line] = true end
    S.uiDirty = true
end

function X.toggleFav(name)
    if not name or name == "(default)" then return end
    if X.favs[name] then X.favs[name] = nil else X.favs[name] = true end
    X.saveFavs()
    S.uiDirty = true
end

function X.visibleSkins(sel, kind)
    local out = { "(default)" }
    local list
    if kind then list = S.cos.lists[kind] else list = S.skinsByWeapon[sel] end
    if not list then return out end
    local q = X.query
    local fav, rest = {}, {}
    for i = 1, #list do
        local s = list[i]
        if s ~= sel then
            local pass = true
            if q ~= "" and not string.find(string.lower(s), q, 1, true) then pass = false end
            if pass and X.favOnly and not X.favs[s] then pass = false end
            if pass then
                if X.favs[s] then fav[#fav + 1] = s else rest[#rest + 1] = s end
            end
        end
    end
    for i = 1, #fav do out[#out + 1] = fav[i] end
    for i = 1, #rest do out[#out + 1] = rest[i] end
    return out
end

-- ═══════════════════════════════════════════════════════════
-- R1K0V UI v5 — rail sections + tab strip, monochrome chrome,
-- contained cards, particle field with constellation + cursor ring
-- ═══════════════════════════════════════════════════════════

local COL = {
    black     = Color3.fromRGB(0, 0, 0),
    edge      = Color3.fromRGB(38, 38, 38),
    hair      = Color3.fromRGB(26, 26, 26),
    bg        = Color3.fromRGB(6, 6, 6),
    side      = Color3.fromRGB(0, 0, 0),
    box       = Color3.fromRGB(10, 10, 10),
    rowBase   = Color3.fromRGB(13, 13, 13),
    rowHover  = Color3.fromRGB(26, 26, 26),
    rowSel    = Color3.fromRGB(44, 44, 44),
    btn       = Color3.fromRGB(18, 18, 18),
    btnHover  = Color3.fromRGB(34, 34, 34),
    bright    = Color3.fromRGB(255, 255, 255),
    text      = Color3.fromRGB(212, 212, 212),
    dim       = Color3.fromRGB(124, 124, 124),
    faint     = Color3.fromRGB(94, 94, 94),
    accent    = Color3.fromRGB(255, 255, 255),
    accentSoft= Color3.fromRGB(178, 178, 178),
    warn      = Color3.fromRGB(196, 196, 196),
    bad       = Color3.fromRGB(255, 255, 255),
    good      = Color3.fromRGB(255, 255, 255),
}

-- One family across the whole menu. Drawing.Fonts.UI is Roblox's Builder Sans —
-- geometric, humanist, genuinely modern; Plex (2) is what read as soft/blurry at
-- 11-14 px because its atlas is hinted for larger sizes. The `mono` field is kept
-- as an alias so every existing call site lands on the same face.
local FONT = {
    main = (Drawing.Fonts and Drawing.Fonts.UI) or 0,
    head = (Drawing.Fonts and Drawing.Fonts.UI) or 0,
    mono = (Drawing.Fonts and Drawing.Fonts.UI) or 0,
    ui   = (Drawing.Fonts and Drawing.Fonts.UI) or 0,
}

-- integer type ramp: fractional Text.Size resamples the glyph atlas and reads as
-- blur, so every size is snapped to a whole pixel and lifted off the 8-9 px floor
local function typeScale(size)
    size = math.floor((size or 14) + 0.5)
    if size <= 9 then return 10 end
    if size == 10 then return 11 end
    if size == 11 then return 12 end
    if size == 12 then return 13 end
    if size == 13 then return 14 end
    return size
end

------------------------------------------------------------
-- geometry: rail 168 + content 568, one grid, nothing past WIN_W - 12
------------------------------------------------------------
local WIN_W, WIN_H = 760, 464
local RAIL_W = 168
local CX = RAIL_W + 12                   -- 180
local CONTENT_W = WIN_W - CX - 12        -- 568
local ROWS = CFG.rows                    -- 14 rows per page
local ROW_H = 19
local CRUMB_Y = 14
local TAB_Y = 32
local TAB_H = 26
local IND_Y = TAB_Y + TAB_H - 1          -- 57
local BOX_Y = 72
local LIST_Y = BOX_Y + 24
local BOX_H = 24 + ROWS * ROW_H + 6      -- 296
local LEFT_W = 190
local RIGHT_X = CX + LEFT_W + 10          -- 380
local RIGHT_W = CONTENT_W - LEFT_W - 10   -- 368
local FOOT_Y = BOX_Y + BOX_H + 12          -- 380
local STATUS_W = CONTENT_W - 140
local CHAR_W = 7

-- tab strip belongs to the skins section only: the 8 weapon groups.
-- charms / finishers / loadout / config are rail destinations, not tabs.
local TABS = {}
for i = 1, #CATEGORIES do
    local c = CATEGORIES[i]
    if c ~= "Charms" and c ~= "Finishers" then TABS[#TABS + 1] = c end
end
local TABW = math.floor(CONTENT_W / #TABS)   -- 71

local KEYNAMES = {
    [0xA0] = "lshift", [0xA1] = "rctrl", [0xA2] = "lctrl", [0xA3] = "ralt",
    [0x10] = "shift", [0x11] = "ctrl", [0x20] = "space", [0x09] = "tab",
}

local LAY = {}

------------------------------------------------------------
-- Drawing helpers
------------------------------------------------------------
local function mkSquare(rx, ry, w, h, color, z, corner, op)
    local d = Drawing.new("Square")
    d.Filled = true
    d.Color = color
    d.Size = Vector2.new(w, h)
    d.Transparency = 1
    d.ZIndex = z or 50
    d.Visible = false
    if corner then pcall(function() d.Corner = corner end) end
    local it = { d = d, rx = rx, ry = ry, w = w, h = h, show = true, vis = false, color = color, placed = false, alpha = 1, op = op or 1, kind = "sq" }
    UI.items[#UI.items + 1] = it
    return it
end

local function mkText(rx, ry, text, color, size, font, center)
    local d = Drawing.new("Text")
    d.Text = text or ""
    d.Size = typeScale(size)
    d.Font = font or FONT.main
    d.Color = color
    d.Outline = false
    pcall(function() d.OutlineColor = Color3.fromRGB(0, 0, 0) end)
    pcall(function() d.Center = center and true or false end)
    d.Transparency = 1
    d.ZIndex = 60
    d.Visible = false
    local it = { d = d, rx = rx, ry = ry, show = true, vis = false, color = color, text = text or "", placed = false, alpha = 1, op = 1, kind = "tx" }
    UI.items[#UI.items + 1] = it
    return it
end

local function moveItem(it, rx, ry)
    if it.rx ~= rx or it.ry ~= ry then
        it.rx, it.ry = rx, ry
        it.placed = false
    end
end

local function setSize(it, w, h)
    if it.w ~= w or it.h ~= h then
        it.w, it.h = w, h
        pcall(function() it.d.Size = Vector2.new(w, h) end)
    end
end

local function setText(it, s)
    if it.text ~= s then
        it.text = s
        it.d.Text = s
    end
end

local function setColor(it, c)
    if it.color ~= c then
        it.color = c
        it.d.Color = c
    end
end

local function setShow(it, b)
    it.show = b and true or false
end

local function setAlpha(it, a)
    a = math.clamp(a, 0, 1)
    it.alpha = a
    pcall(function() it.d.Transparency = a end)
end

-- right alignment: proportional faces have no monospace grid, so measure the
-- real glyph run when the executor exposes TextBounds and fall back to the
-- 7 px/char estimate otherwise. The Text == s guard keeps a lagging bounds
-- value from ever being applied to a different string.
local function setRight(it, right, s)
    setText(it, s)
    local w = #s * CHAR_W
    local ok, tw = pcall(function()
        if it.d.Text == s then
            local b = it.d.TextBounds
            if b and b.X and b.X > 0 then return b.X end
        end
        return nil
    end)
    if ok and tw then w = tw end
    local rx = right - w
    if it.rx ~= rx then
        it.rx = rx
        it.placed = false
    end
end

local function fitTrunc(s, px)
    s = tostring(s or "")
    local n = math.floor(px / CHAR_W)
    if #s <= n then return s, false end
    return string.sub(s, 1, math.max(1, n - 2)) .. "..", true
end

local function fit(s, px)
    return (fitTrunc(s, px))
end

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function smoothstep(t)
    t = math.clamp(t, 0, 1)
    return t * t * (3 - 2 * t)
end

------------------------------------------------------------
-- Particle field — two layers, constellation links, cursor ring.
-- Lives between the black shell (Z 40-43) and the boxes (Z 51+).
------------------------------------------------------------
local Part = { ready = false, dots = {}, lines = {}, t = 0 }
local PMIN_X, PMAX_X = 10, WIN_W - 10
local PMIN_Y, PMAX_Y = 10, WIN_H - 10
local PCAP = 62

function Part.init()
    if Part.ready then return end
    local probe
    if not pcall(function() probe = Drawing.new("Circle") end) or not probe then return end
    local okRadius = pcall(function() probe.Radius = 4 end)
    local okFilled = pcall(function() probe.Filled = false end)
    local okThick = pcall(function() probe.Thickness = 1 end)
    pcall(function() probe:Remove() end)
    if not okRadius then return end

    Part.ready = true
    Part.dots = {}
    Part.lines = {}
    for i = 1, PCAP do
        local slow = i <= 28
        local d = Drawing.new("Circle")
        d.Filled = true
        d.Color = COL.bright
        d.Radius = slow and (1.1 + math.random() * 1.1) or (2.2 + math.random() * 1.7)
        pcall(function() d.Transparency = slow and 0.22 or 0.5 end)
        d.ZIndex = 55
        d.Visible = false
        Part.dots[i] = {
            d = d,
            x = PMIN_X + math.random() * (PMAX_X - PMIN_X),
            y = PMIN_Y + math.random() * (PMAX_Y - PMIN_Y),
            vx = (math.random() - 0.5) * (slow and 16 or 34),
            vy = (math.random() - 0.5) * (slow and 16 or 34),
            r = d.Radius,
            seed = math.random() * 6.28,
            base = slow and 0.18 or 0.36,
            spd = slow and 0.5 or 1.0,
        }
    end
    for i = 1, PCAP do
        local l = Drawing.new("Line")
        pcall(function() l.Thickness = 1 end)
        l.Color = COL.bright
        pcall(function() l.Transparency = 0 end)
        l.ZIndex = 54
        l.Visible = false
        Part.lines[i] = l
    end
    if okFilled and okThick then
        local function ring(z, rr, a)
            local c = Drawing.new("Circle")
            pcall(function() c.Filled = false end)
            pcall(function() c.Thickness = 1 end)
            c.Color = COL.bright
            pcall(function() c.Radius = rr end)
            pcall(function() c.Transparency = a end)
            c.ZIndex = z
            c.Visible = false
            return c
        end
        Part.ring1 = ring(57, 9, 0.3)
        Part.ring2 = ring(56, 17, 0.13)
    end
end

function Part.update(dt, alpha, mx, my, inside)
    if not Part.ready then return end
    if dt > 0.05 then dt = 0.05 end
    Part.t = Part.t + dt
    local dots = Part.dots
    local damp = math.exp(-1.42 * dt)
    local hide = alpha <= 0.03
    local R = 126

    for i = 1, #dots do
        local b = dots[i]
        local d = b.d
        if hide then
            if d.Visible then d.Visible = false end
        else
            b.seed = b.seed + dt * b.spd * (0.5 + (i % 5) * 0.06)
            b.vx = b.vx + math.sin(b.seed * 1.7 + i * 0.9) * 24 * dt
            b.vy = b.vy + math.cos(b.seed * 1.3 + i * 0.6) * 24 * dt

            local near = 0
            if inside then
                local dx, dy = b.x - mx, b.y - my
                local d2 = dx * dx + dy * dy
                if d2 < R * R then
                    local dist = math.sqrt(d2)
                    if dist < 5 then dist = 5 end
                    near = 1 - dist / R
                    local f = near * 1650 * dt
                    b.vx = b.vx + dx / dist * f
                    b.vy = b.vy + dy / dist * f
                end
            end

            b.vx = b.vx * damp
            b.vy = b.vy * damp

            local sp = math.sqrt(b.vx * b.vx + b.vy * b.vy)
            local cap = 132 * b.spd
            if sp > cap then
                b.vx = b.vx / sp * cap
                b.vy = b.vy / sp * cap
                sp = cap
            end

            b.x = b.x + b.vx * dt
            b.y = b.y + b.vy * dt

            if b.x < PMIN_X then b.x = PMIN_X; b.vx = math.abs(b.vx) * 0.8 end
            if b.x > PMAX_X then b.x = PMAX_X; b.vx = -math.abs(b.vx) * 0.8 end
            if b.y < PMIN_Y then b.y = PMIN_Y; b.vy = math.abs(b.vy) * 0.8 end
            if b.y > PMAX_Y then b.y = PMAX_Y; b.vy = -math.abs(b.vy) * 0.8 end

            local a = alpha * math.min(0.66, b.base + (sp / cap) * 0.18 + near * 0.26)
            d.Radius = b.r * (1 + (sp / cap) * 0.25 + near * 0.35)
            d.Position = Vector2.new(UI.x + b.x, UI.y + b.y)
            pcall(function() d.Transparency = a end)
            d.Visible = true
        end
    end

    -- constellation: nearest dots linked, alpha falls off with distance
    local lines = Part.lines
    local li = 0
    if not hide then
        local LIM, LIM2 = 74, 74 * 74
        for i = 1, #dots do
            local a = dots[i]
            for j = i + 1, #dots do
                local b = dots[j]
                local dx, dy = a.x - b.x, a.y - b.y
                local d2 = dx * dx + dy * dy
                if d2 < LIM2 then
                    li = li + 1
                    if li > #lines then break end
                    local l = lines[li]
                    l.From = Vector2.new(UI.x + a.x, UI.y + a.y)
                    l.To = Vector2.new(UI.x + b.x, UI.y + b.y)
                    pcall(function() l.Transparency = alpha * 0.22 * (1 - math.sqrt(d2) / LIM) end)
                    l.Visible = true
                end
            end
            if li > #lines then break end
        end
    end
    for i = li + 1, #lines do
        if lines[i].Visible then lines[i].Visible = false end
    end

    -- cursor rings: one locked to the mouse, one trailing
    local r1, r2 = Part.ring1, Part.ring2
    if r1 then
        if hide or not inside then
            if r1.Visible then r1.Visible = false end
            if r2.Visible then r2.Visible = false end
            Part.rx, Part.ry = nil, nil
        else
            Part.rx = lerp(Part.rx or mx, mx, 0.14)
            Part.ry = lerp(Part.ry or my, my, 0.14)
            r1.Position = Vector2.new(UI.x + mx, UI.y + my)
            r2.Position = Vector2.new(UI.x + Part.rx, UI.y + Part.ry)
            pcall(function() r1.Transparency = alpha * 0.30 end)
            pcall(function() r2.Transparency = alpha * 0.13 end)
            r1.Visible = true
            r2.Visible = true
        end
    end
end

function Part.remove()
    if not Part.ready then return end
    for i = 1, #Part.dots do
        pcall(function() Part.dots[i].d:Remove() end)
    end
    for i = 1, #Part.lines do
        pcall(function() Part.lines[i]:Remove() end)
    end
    if Part.ring1 then pcall(function() Part.ring1:Remove() end) end
    if Part.ring2 then pcall(function() Part.ring2:Remove() end) end
    Part.ready = false
    Part.dots = {}
    Part.lines = {}
    Part.ring1 = nil
    Part.ring2 = nil
end


------------------------------------------------------------
-- Notifications — contained cards, top-center, slide + fade,
-- glyph box, wrapped body, draining progress line
------------------------------------------------------------
local Notifs = {}
local NOTIF_W = 320
local NOTIF_GAP = 8

local function wrapLines(s, maxc, maxl)
    s = tostring(s or "")
    local out, line = {}, ""
    for word in string.gmatch(s, "%S+") do
        if line == "" then
            line = word
        elseif #line + 1 + #word <= maxc then
            line = line .. " " .. word
        else
            out[#out + 1] = line
            line = word
            if #out >= maxl then break end
        end
    end
    if #out < maxl then
        if line ~= "" then out[#out + 1] = line end
    elseif line ~= "" and #out > 0 then
        local last = out[#out]
        if #last + 2 <= maxc then
            out[#out] = last .. ".."
        else
            out[#out] = string.sub(last, 1, maxc - 2) .. ".."
        end
    end
    if #out == 0 then out[1] = "" end
    for i = 1, #out do
        if #out[i] > maxc then out[i] = string.sub(out[i], 1, maxc - 2) .. ".." end
    end
    return out
end

local function pushNotify(title, body, dur, variant)
    dur = dur or 3.2
    variant = variant or "info"
    local inv = variant == "error"
    local fg = inv and COL.black or COL.bright
    local bodyCol = inv and Color3.fromRGB(58, 58, 58) or COL.text
    local cardCol = inv and COL.bright or COL.black
    local barCol = inv and COL.black or COL.bright
    local glyph = inv and "!" or "i"
    local maxc = math.floor((NOTIF_W - 62) / CHAR_W)
    local lines = wrapLines(body, maxc, 2)
    local h = 44 + #lines * 15
    local bag = {}

    local function sq(rx, ry, w, hh, c, z, corner)
        local d = Drawing.new("Square")
        d.Filled = true
        d.Color = c
        d.Size = Vector2.new(w, hh)
        d.Transparency = 1
        d.ZIndex = z or 120
        d.Visible = false
        if corner then pcall(function() d.Corner = corner end) end
        bag[#bag + 1] = { d = d, rx = rx, ry = ry, kind = "sq" }
        return d
    end
    local function tx(rx, ry, s, c, sz, font)
        local d = Drawing.new("Text")
        d.Text = s
        d.Size = typeScale(sz)
        d.Font = font or FONT.main
        d.Color = c
        d.Outline = false
        d.Transparency = 1
        d.ZIndex = 122
        d.Visible = false
        bag[#bag + 1] = { d = d, rx = rx, ry = ry, kind = "tx" }
        return d
    end

    sq(0, 0, NOTIF_W, h, COL.edge, 120, 7)
    sq(1, 1, NOTIF_W - 2, h - 2, cardCol, 121, 6)
    -- glyph box: white plate on an error card, black plate on an info card
    sq(12, 12, 20, 20, inv and COL.black or COL.bright, 122, 3)
    tx(18, 14, glyph, inv and COL.bright or COL.black, 12, FONT.main)
    -- title
    tx(40, 9, tostring(title or "R1K0V"), fg, 13, FONT.head)
    -- body
    for i = 1, #lines do
        tx(40, 28 + (i - 1) * 15, lines[i], bodyCol, 12, FONT.main)
    end
    -- progress track + fill (fill is the last item, resized per frame)
    sq(14, h - 6, NOTIF_W - 28, 1, inv and Color3.fromRGB(150, 150, 150) or Color3.fromRGB(64, 64, 64), 123)
    local prog = sq(14, h - 6, NOTIF_W - 28, 1, barCol, 124)

    local n = { bag = bag, w = NOTIF_W, h = h, t0 = os.clock(), dur = dur, y = -h - 10, prog = { d = prog } }
    Notifs[#Notifs + 1] = n
    while #Notifs > 3 do
        local old = table.remove(Notifs, 1)
        for _, it in ipairs(old.bag) do pcall(function() it.d:Remove() end) end
    end
    return n
end

local function tickNotifs()
    local now = os.clock()
    local vs = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
    local vx = vs and vs.X or 1920
    local stack = 16
    for i = #Notifs, 1, -1 do
        local n = Notifs[i]
        local age = now - n.t0
        local alpha = 1
        if age < 0.18 then
            alpha = smoothstep(age / 0.18)
        elseif age > n.dur - 0.5 then
            alpha = 1 - smoothstep((age - (n.dur - 0.5)) / 0.5)
        end
        if age >= n.dur or alpha <= 0.02 then
            for _, it in ipairs(n.bag) do pcall(function() it.d:Remove() end) end
            table.remove(Notifs, i)
        else
            n.y = lerp(n.y, stack, 0.2)
            local nx = math.max(8, math.floor((vx - n.w) / 2))
            local ny = math.floor(n.y)
            for _, it in ipairs(n.bag) do
                it.d.Position = Vector2.new(nx + it.rx, ny + it.ry)
                pcall(function() it.d.Transparency = alpha end)
                it.d.Visible = true
            end
            local k = math.clamp(1 - age / n.dur, 0, 1)
            n.prog.d.Size = Vector2.new(math.max(0, (n.w - 28) * k), 1)
            pcall(function() n.prog.d.Transparency = alpha end)
            stack = stack + n.h + NOTIF_GAP
        end
    end
end

-- bridge setStatus into cards; identical text is deduped for 1.2s
local _rawSetStatus = setStatus
setStatus = function(ok, fmt, ...)
    _rawSetStatus(ok, fmt, ...)
    local msg = S.status
    if not msg or msg == "" then return end
    local now = os.clock()
    if UI._lastNotifMsg == msg and now - (UI._lastNotifAt or 0) < 1.2 then return end
    UI._lastNotifMsg = msg
    UI._lastNotifAt = now
    pushNotify("R1K0V", msg, ok and 2.8 or 3.6, ok and "info" or "error")
end

------------------------------------------------------------
-- Buttons / rows / boxes
------------------------------------------------------------
local function textButton(rx, ry, label, fn, size, font)
    local b = { rx = rx - 6, ry = ry - 4, w = #label * CHAR_W + 14, h = 22, fn = fn, on = true, label = label }
    b.tx = mkText(rx, ry, label, COL.dim, size or 13, font)
    UI.buttons[#UI.buttons + 1] = b
    return b
end

local function boxButton(rx, ry, label, fn)
    local w = #label * CHAR_W + 22
    local b = { rx = rx, ry = ry, w = w, h = 22, fn = fn, on = true, boxed = true }
    b.edge = mkSquare(rx, ry, w, 22, COL.edge, 52, 6)
    b.sq = mkSquare(rx + 1, ry + 1, w - 2, 20, COL.btn, 53, 5)
    b.tx = mkText(rx + 11, ry + 4, label, COL.text, 13)
    UI.buttons[#UI.buttons + 1] = b
    return b
end

local function makeRow(i)
    local y = LIST_Y + (i - 1) * ROW_H
    local row = { i = i, rx = 0, ry = y, w = 0, h = ROW_H, right = 0, textW = 0, on = false, clickable = true, subOn = false, starOn = false }
    row.sq = mkSquare(0, y, 10, ROW_H, COL.rowBase, 52, 4)
    row.bar = mkSquare(0, y + 4, 2, ROW_H - 8, COL.accent, 54, 1)
    row.tx = mkText(0, y + 2, "", COL.text, 13)
    row.sub = mkText(0, y + 3, "", COL.dim, 12)
    row.mark = mkText(0, y + 2, "", COL.dim, 11, FONT.mono)
    return row
end

local function makeBox(x, w)
    local a = mkSquare(x, BOX_Y, w, BOX_H, COL.edge, 51, 7)
    local b = mkSquare(x + 1, BOX_Y + 1, w - 2, BOX_H - 2, COL.box, 52, 6)
    local c = mkSquare(x + 1, BOX_Y + 21, w - 2, 1, COL.edge, 53)
    return { a = a, b = b, c = c, x = x, w = w }
end

local function resizeBox(box, x, w)
    setSize(box.a, w, BOX_H); moveItem(box.a, x, BOX_Y)
    setSize(box.b, w - 2, BOX_H - 2); moveItem(box.b, x + 1, BOX_Y + 1)
    setSize(box.c, w - 2, 1); moveItem(box.c, x + 1, BOX_Y + 21)
    box.x, box.w = x, w
end

local function showBox(box, b)
    setShow(box.a, b)
    setShow(box.b, b)
    setShow(box.c, b)
end

local function layoutRow(row, x, w, star, subX)
    local y = LIST_Y + (row.i - 1) * ROW_H
    local tx0 = star and 24 or 12
    row.rx, row.ry, row.w = x + 1, y, w - 2
    row.right = x + w - 12
    row.textW = w - 12 - tx0 - (subX and math.floor(w * 0.42) or 0)
    setSize(row.sq, w - 2, ROW_H)
    moveItem(row.sq, x + 1, y)
    moveItem(row.bar, x + 1, y + 4)
    moveItem(row.tx, x + tx0, y + 1)
    moveItem(row.mark, x + w - 44, y + 1)
    if row.star then moveItem(row.star, x + 8, y + 1) end
    if subX then
        moveItem(row.sub, x + math.floor(w * 0.42), y + 2)
    end
    if row.starBtn then
        row.starBtn.rx, row.starBtn.ry, row.starBtn.w, row.starBtn.h = x + 1, y, 20, ROW_H
    end
end

local function layoutPager(p, x, w, on)
    local right = x + w - 12
    p.next.rx, p.next.ry = right - CHAR_W - 6, BOX_Y
    p.prev.rx, p.prev.ry = right - 9 * CHAR_W - 10, BOX_Y
    moveItem(p.text, right - 7 * CHAR_W, BOX_Y + 4)
    p.next.on, p.prev.on = on, on
    setShow(p.text, on)
end

LAY.goto = function(id)
    if UI.section == id then
        if id == "skins" then
            UI.filter = "All"
            UI.wpage = 1
            UI.spage = 1
            S.uiDirty = true
        end
        return
    end
    UI.section = id
    UI.wsel = nil
    UI.wpage, UI.spage = 1, 1
    UI.filter = UI.filter or "All"
    X.focus = false
    S.uiDirty = true
end


------------------------------------------------------------
-- buildUI
------------------------------------------------------------
local function loadPos()
    local ok, t = pcall(readfile, CFG.dir .. "/ui.txt")
    if not ok or type(t) ~= "string" then return false end
    local x, y = string.match(t, "^%s*(-?%d+)%s*,%s*(-?%d+)")
    if not x then return false end
    UI.x, UI.y = tonumber(x), tonumber(y)
    return true
end

local function buildUI()
    UI.section = UI.section or "skins"
    UI.filter = UI.filter or "All"
    UI.cat = "All"
    UI.wsel = nil
    UI.wpage, UI.spage = 1, 1
    UI.wlist, UI.slist = {}, {}
    UI.moved = true
    UI.hover = nil
    UI.hoverRow = nil
    UI.boxed = {}
    UI.rail = {}
    UI.tabs = {}
    UI.openAlpha = CFG.startOpen and 1 or 0
    UI.targetOpen = CFG.startOpen and true or false

    -- shell: black plate over a black drop shadow
    mkSquare(-3, 5, WIN_W + 6, WIN_H + 6, COL.black, 37, 12, 0.55)
    mkSquare(1, 2, WIN_W - 2, WIN_H - 2, COL.black, 38, 11, 0.85)
    mkSquare(0, 0, WIN_W, WIN_H, COL.black, 40, 10)
    mkSquare(1, 1, WIN_W - 2, WIN_H - 2, COL.edge, 41, 9)
    mkSquare(2, 2, WIN_W - 4, WIN_H - 4, COL.bg, 42, 8)
    mkSquare(2, 2, RAIL_W - 2, WIN_H - 4, COL.side, 43, 8)
    mkSquare(RAIL_W, 12, 1, WIN_H - 24, COL.edge, 48)
    Part.init()

    -- wordmark only — no image, no badge
    mkText(18, 16, "R1K0V", COL.bright, 20, FONT.mono)
    mkText(18, 40, "skin changer", COL.faint, 10, FONT.mono)
    mkSquare(14, 60, RAIL_W - 28, 1, COL.edge, 48)

    -- window close (hides the menu, the script keeps running)
    UI.closeBtn = { rx = WIN_W - 36, ry = 9, w = 26, h = 26, on = true, fn = function()
        UI.targetOpen = false
        UI.open = false
        X.focus = false
        S.uiDirty = true
    end }
    UI.closeSq = mkSquare(WIN_W - 36, 9, 26, 26, COL.btn, 52, 5)
    UI.closeTx = mkText(WIN_W - 27, 12, "x", COL.dim, 13, FONT.mono)
    UI.buttons[#UI.buttons + 1] = UI.closeBtn

    -- rail: grouped sections with counts
    local groups = {
        { head = "collection", items = {
            { id = "skins", label = "skins", count = function() return #S.weapons end },
            { id = "charms", label = "charms", count = function() return #S.cos.lists.charm end },
            { id = "finishers", label = "finishers", count = function() return #S.cos.lists.finisher end },
        } },
        { head = "loadout", items = {
            { id = "equipped", label = "equipped", count = nil },
        } },
        { head = "system", items = {
            { id = "config", label = "config", count = nil },
        } },
    }
    local gy = 64
    for gi = 1, #groups do
        local g = groups[gi]
        mkText(20, gy, g.head, COL.faint, 9, FONT.mono)
        gy = gy + 20
        for ii = 1, #g.items do
            local spec = g.items[ii]
            local b = { rx = 8, ry = gy, w = RAIL_W - 16, h = 26, on = true, id = spec.id, getCount = spec.count }
            b.sq = mkSquare(8, gy, RAIL_W - 16, 26, COL.rowHover, 52, 5)
            b.bar = mkSquare(8, gy + 6, 2, 14, COL.accent, 54, 1)
            b.tx = mkText(20, gy + 5, spec.label, COL.dim, 13)
            b.cnt = mkText(0, gy + 7, "", COL.faint, 10, FONT.mono)
            b.fn = function() LAY.goto(spec.id) end
            UI.buttons[#UI.buttons + 1] = b
            UI.rail[#UI.rail + 1] = b
            gy = gy + 28
        end
        mkSquare(14, gy + 4, RAIL_W - 28, 1, COL.edge, 48)
        gy = gy + 18
    end

    -- rail session block
    mkText(20, gy - 2, "session", COL.faint, 9, FONT.mono)
    mkText(20, gy + 18, "offsets", COL.dim, 11)
    UI.sesOff = mkText(0, gy + 18, "", COL.text, 10, FONT.mono)
    mkText(20, gy + 34, "picks", COL.dim, 11)
    UI.sesPick = mkText(0, gy + 34, "", COL.text, 10, FONT.mono)
    mkText(20, gy + 50, "toggle", COL.dim, 11)
    UI.sesKey = mkText(0, gy + 50, "", COL.text, 10, FONT.mono)
    mkText(20, WIN_H - 26, "tab  sections", COL.faint, 9, FONT.mono)
    mkText(20, WIN_H - 14, "esc  close", COL.faint, 9, FONT.mono)

    -- breadcrumb: section / filter, both clickable
    UI.crumbA = mkText(CX, CRUMB_Y, "weapons", COL.dim, 10, FONT.mono)
    UI.crumbSep = mkText(CX + 60, CRUMB_Y, "/", COL.faint, 10, FONT.mono)
    UI.crumbB = mkText(CX + 76, CRUMB_Y, "", COL.bright, 10, FONT.mono)
    UI.crumbMeta = mkText(CX + CONTENT_W - 80, CRUMB_Y, "", COL.faint, 9, FONT.mono)
    UI.crumbBtnA = { rx = CX - 6, ry = CRUMB_Y - 4, w = 92, h = 18, on = true, fn = function()
        UI.filter = "All"
        UI.wpage = 1
        S.uiDirty = true
    end }
    UI.crumbBtnB = { rx = CX + 70, ry = CRUMB_Y - 4, w = 80, h = 18, on = false, fn = function()
        UI.filter = "All"
        UI.wpage = 1
        S.uiDirty = true
    end }
    UI.buttons[#UI.buttons + 1] = UI.crumbBtnA
    UI.buttons[#UI.buttons + 1] = UI.crumbBtnB

    -- tab strip (skins only), equal width, sliding indicator
    for i = 1, #TABS do
        local tx0 = CX + (i - 1) * TABW
        local b = { rx = tx0, ry = TAB_Y, w = TABW, h = TAB_H, on = true, name = TABS[i] }
        b.tx = mkText(tx0 + TABW * 0.5, TAB_Y + 7, string.lower(TABS[i]), COL.dim, 11, FONT.main, true)
        b.fn = function()
            UI.filter = TABS[i]
            UI.wpage = 1
            UI.spage = 1
            S.uiDirty = true
        end
        UI.buttons[#UI.buttons + 1] = b
        UI.tabs[i] = b
    end
    UI.tabLine = mkSquare(CX, IND_Y + 2, CONTENT_W, 1, COL.hair, 48)
    UI.tabInd = mkSquare(CX, IND_Y, TABW, 2, COL.bright, 54, 1)
    UI.indX, UI.indW = CX, TABW
    UI.indTX, UI.indTW = CX, TABW

    -- boxes
    UI.lbox = makeBox(CX, LEFT_W)
    UI.rbox = makeBox(RIGHT_X, RIGHT_W)
    UI.leftHead = mkText(CX + 12, BOX_Y + 4, "weapon", COL.faint, 10, FONT.mono)
    UI.rightHead = mkText(RIGHT_X + 12, BOX_Y + 4, "skin", COL.faint, 10, FONT.mono)

    -- page tracks on the inner edge of each list
    UI.wtrack = mkSquare(CX + LEFT_W - 5, LIST_Y, 2, ROWS * ROW_H, COL.hair, 53, 1)
    UI.wthumb = mkSquare(CX + LEFT_W - 5, LIST_Y, 2, 20, COL.dim, 54, 1)
    UI.strack = mkSquare(RIGHT_X + RIGHT_W - 5, LIST_Y, 2, ROWS * ROW_H, COL.hair, 53, 1)
    UI.sthum = mkSquare(RIGHT_X + RIGHT_W - 5, LIST_Y, 2, 20, COL.dim, 54, 1)
    UI.wtrack.show = false
    UI.wthumb.show = false
    UI.strack.show = false
    UI.sthum.show = false

    local function pager(x, w, key)
        local right = x + w - 12
        local p = {}
        p.next = textButton(right - CHAR_W, BOX_Y + 4, ">", function()
            local list = key == "w" and UI.wlist or UI.slist
            local page = key == "w" and UI.wpage or UI.spage
            if page * ROWS >= #list then return end
            if key == "w" then UI.wpage = UI.wpage + 1 else UI.spage = UI.spage + 1 end
            S.uiDirty = true
        end)
        p.text = mkText(right - 7 * CHAR_W, BOX_Y + 4, "1/1", COL.faint, 10, FONT.mono)
        p.prev = textButton(right - 9 * CHAR_W - 4, BOX_Y + 4, "<", function()
            local page = key == "w" and UI.wpage or UI.spage
            if page <= 1 then return end
            if key == "w" then UI.wpage = UI.wpage - 1 else UI.spage = UI.spage - 1 end
            S.uiDirty = true
        end)
        return p
    end
    UI.wpager = pager(CX, LEFT_W, "w")
    UI.spager = pager(RIGHT_X, RIGHT_W, "s")

    -- rows: primary list (left, or the wide pane) + secondary list (right)
    UI.wrows = {}
    UI.srows = {}
    for i = 1, ROWS do
        local row = makeRow(i)
        layoutRow(row, CX, LEFT_W, false, false)
        UI.buttons[#UI.buttons + 1] = row
        UI.wrows[i] = row

        local sr = makeRow(i)
        sr.star = mkText(0, 0, "*", COL.faint, 13, FONT.ui)
        sr.starBtn = { rx = 0, ry = 0, w = 20, h = ROW_H, on = false, fn = nil }
        layoutRow(sr, RIGHT_X, RIGHT_W, true, false)
        UI.buttons[#UI.buttons + 1] = sr.starBtn
        UI.buttons[#UI.buttons + 1] = sr
        UI.srows[i] = sr
    end

    -- controls
    UI.enable = { rx = CX, ry = FOOT_Y, w = 84, h = 22, on = true, fn = function()
        S.enabled = not S.enabled
        S.uiDirty = true
    end }
    UI.enableEdge = mkSquare(CX, FOOT_Y, 84, 22, COL.edge, 52, 5)
    UI.enable.fill = mkSquare(CX + 1, FOOT_Y + 1, 82, 20, COL.bright, 53, 4)
    UI.enable.tx = mkText(CX + 42, FOOT_Y + 4, "enabled", COL.black, 12, FONT.mono, true)
    UI.buttons[#UI.buttons + 1] = UI.enable

    local SX = CX + 92
    UI.search = { rx = SX, ry = FOOT_Y, w = 190, h = 22, on = true, fn = function()
        X.focus = true
        S.uiDirty = true
    end }
    UI.searchEdge = mkSquare(SX, FOOT_Y, 190, 22, COL.edge, 52, 5)
    UI.searchBg = mkSquare(SX + 1, FOOT_Y + 1, 188, 20, COL.box, 53, 4)
    UI.searchTx = mkText(SX + 10, FOOT_Y + 4, "/ search", COL.dim, 12)
    UI.buttons[#UI.buttons + 1] = UI.search

    UI.clearQ = { rx = SX + 168, ry = FOOT_Y, w = 18, h = 22, on = false, fn = function()
        X.query = ""
        X.focus = false
        UI.spage = 1
        S.uiDirty = true
    end }
    UI.clearQ.tx = mkText(SX + 172, FOOT_Y + 4, "x", COL.dim, 11, FONT.mono)
    UI.buttons[#UI.buttons + 1] = UI.clearQ

    UI.searchCount = mkText(SX + 196, FOOT_Y + 5, "", COL.faint, 10, FONT.mono)

    UI.favBtn = boxButton(526, FOOT_Y, "favs", function()
        X.favOnly = not X.favOnly
        UI.spage = 1
        S.uiDirty = true
    end)
    UI.boxed[#UI.boxed + 1] = UI.favBtn
    UI.boxed[#UI.boxed + 1] = boxButton(584, FOOT_Y, "clear all", function() clearAll() end)
    UI.boxed[#UI.boxed + 1] = boxButton(677, FOOT_Y, "restore", function()
        if UI.wsel then choose(UI.wsel, "(default)", false) end
    end)

    -- footer
    mkSquare(CX, FOOT_Y + 30, CONTENT_W, 1, COL.edge, 51)
    UI.dotRing = mkSquare(CX, FOOT_Y + 40, 10, 10, COL.faint, 52, 3)
    UI.dot = mkSquare(CX + 2, FOOT_Y + 42, 6, 6, COL.bright, 53, 2)
    UI.dotHole = mkSquare(CX + 2, FOOT_Y + 42, 6, 6, COL.bg, 54, 2)
    UI.dotRing.show = false
    UI.dotHole.show = false
    UI.status1 = mkText(CX + 16, FOOT_Y + 36, "", COL.text, 12)
    UI.status2 = mkText(CX + 16, FOOT_Y + 52, "", COL.dim, 9, FONT.mono)
    UI.keyTx = mkText(CX + CONTENT_W - 80, FOOT_Y + 36, "", COL.faint, 9, FONT.mono)
    UI.retryTx = mkText(CX + CONTENT_W - 80, FOOT_Y + 52, "", COL.faint, 9, FONT.mono)

    -- tooltip for clipped names
    UI.tipEdge = mkSquare(0, 0, 100, 22, COL.edge, 130, 4)
    UI.tipBg = mkSquare(0, 0, 98, 20, COL.black, 131, 3)
    UI.tipTx = mkText(0, 0, "", COL.bright, 10, FONT.mono)
    UI.tipEdge.show = false
    UI.tipBg.show = false
    UI.tipTx.show = false

    -- empty states
    UI.emptyL = mkText(CX, BOX_Y, "", COL.faint, 11, FONT.mono, true)
    UI.emptyR = mkText(RIGHT_X, BOX_Y, "", COL.faint, 11, FONT.mono, true)
    UI.emptyL.show = false
    UI.emptyR.show = false

    if not loadPos() then
        local cam = workspace.CurrentCamera
        local vs = cam and cam.ViewportSize
        if vs and vs.X and vs.X > WIN_W and vs.Y > WIN_H then
            UI.x = math.floor((vs.X - WIN_W) / 2)
            UI.y = math.floor((vs.Y - WIN_H) / 2)
        end
    end

    pushNotify("R1K0V", "skin changer ready · v5", 2.6, "info")
    S.uiDirty = true
end


------------------------------------------------------------
-- style / refresh
------------------------------------------------------------
local function styleRow(row, shown, hover, chosen, textColor)
    setShow(row.sq, shown)
    setColor(row.sq, chosen and COL.rowSel or (hover and COL.rowHover or COL.rowBase))
    setShow(row.bar, shown and chosen)
    setShow(row.tx, shown)
    setShow(row.mark, shown)
    setShow(row.sub, shown and row.subOn)
    if row.star then setShow(row.star, shown and row.starOn) end
    if row.starBtn then row.starBtn.on = shown and row.starOn or false end
    if shown then setColor(row.tx, textColor or COL.text) end
    row.on = shown and row.clickable
end

local function stylePager(p, page, pages)
    setText(p.text, string.format("%d/%d", page, pages))
end

local function refreshUI()
    S.uiDirty = false

    -- section drives UI.cat so the engine's uiKind() stays authoritative
    if UI.section == "charms" then
        UI.cat = "Charms"
    elseif UI.section == "finishers" then
        UI.cat = "Finishers"
    elseif UI.section == "skins" then
        UI.cat = UI.filter or "All"
    else
        UI.cat = "All"
    end

    local kind = uiKind()
    local single = UI.section == "equipped" or UI.section == "config"
    local desired = kind and S.cos.desired[kind] or S.desired

    -- primary list
    local wl = {}
    if UI.section == "equipped" then
        for i = 1, #S.weapons do
            local w = S.weapons[i]
            if S.desired[w] or S.applied[w] then wl[#wl + 1] = w end
        end
    elseif UI.section == "config" then
        wl = { "enabled", "favorites only", "clear all overrides", "toggle key", "offsets", "applied picks", "log lines" }
    elseif kind then
        wl = S.cos.lists[kind] or {}
    else
        for i = 1, #S.weapons do
            local w = S.weapons[i]
            local cat = CATEGORY[w] or "Utility"
            if UI.filter == "All" or cat == UI.filter then wl[#wl + 1] = w end
        end
    end
    UI.wlist = wl
    local wpages = math.max(1, math.ceil(#wl / ROWS))
    UI.wpage = math.clamp(UI.wpage, 1, wpages)

    local sel = UI.wsel
    local sl = {}
    if not single and sel then
        sl = X.visibleSkins(sel, kind) or {}
    end
    UI.slist = sl
    local spages = math.max(1, math.ceil(#sl / ROWS))
    UI.spage = math.clamp(UI.spage, 1, spages)

    -- rail state
    for i = 1, #UI.rail do
        local b = UI.rail[i]
        local active = b.id == UI.section
        setColor(b.tx, active and COL.bright or (UI.hover == b and COL.text or COL.dim))
        setShow(b.bar, active)
        setShow(b.sq, (UI.hover == b) and not active)
        local n = b.getCount and b.getCount() or nil
        if n and n > 0 then
            setShow(b.cnt, true)
            setRight(b.cnt, RAIL_W - 14, tostring(n))
            setColor(b.cnt, active and COL.text or COL.faint)
        else
            setShow(b.cnt, false)
        end
    end

    -- breadcrumb
    local secName = "weapons"
    if UI.section == "charms" then secName = "charms"
    elseif UI.section == "finishers" then secName = "finishers"
    elseif UI.section == "equipped" then secName = "loadout"
    elseif UI.section == "config" then secName = "system"
    end
    setText(UI.crumbA, secName)
    local aEnd = CX + #secName * CHAR_W
    moveItem(UI.crumbSep, aEnd + 8, CRUMB_Y)
    moveItem(UI.crumbB, aEnd + 20, CRUMB_Y)
    local hasFilter = UI.section == "skins" and (UI.filter or "All") ~= "All"
    setShow(UI.crumbSep, hasFilter)
    setShow(UI.crumbB, hasFilter)
    UI.crumbBtnB.on = hasFilter
    if hasFilter then
        setText(UI.crumbB, string.lower(UI.filter))
        UI.crumbBtnB.rx = aEnd + 14
        UI.crumbBtnB.w = #UI.filter * CHAR_W + 16
    end
    local meta = ""
    if UI.section == "skins" then meta = #wl .. " weapons"
    elseif UI.section == "charms" then meta = #wl .. " charms"
    elseif UI.section == "finishers" then meta = #wl .. " finishers"
    elseif UI.section == "equipped" then meta = #wl .. " set"
    end
    if meta ~= "" then setRight(UI.crumbMeta, CX + CONTENT_W, meta) end
    setShow(UI.crumbMeta, meta ~= "")

    -- tabs
    local showTabs = UI.section == "skins"
    for i = 1, #UI.tabs do
        local b = UI.tabs[i]
        b.on = showTabs
        setShow(b.tx, showTabs)
        local active = showTabs and (UI.filter or "All") == b.name
        setColor(b.tx, active and COL.bright or (UI.hover == b and COL.text or COL.dim))
        if active then
            UI.indTX = b.rx
            UI.indTW = b.w
        end
    end
    setShow(UI.tabInd, showTabs)

    -- boxes + heads + pagers
    if single then
        showBox(UI.lbox, false)
        resizeBox(UI.rbox, CX, CONTENT_W)
        setShow(UI.leftHead, false)
        moveItem(UI.rightHead, CX + 12, BOX_Y + 4)
        layoutPager(UI.wpager, CX, CONTENT_W, true)
        layoutPager(UI.spager, RIGHT_X, RIGHT_W, false)
    else
        showBox(UI.lbox, true)
        resizeBox(UI.rbox, RIGHT_X, RIGHT_W)
        setShow(UI.leftHead, true)
        moveItem(UI.rightHead, RIGHT_X + 12, BOX_Y + 4)
        layoutPager(UI.wpager, CX, LEFT_W, true)
        layoutPager(UI.spager, RIGHT_X, RIGHT_W, true)
    end

    local headL, headR = "weapon", "skin"
    if UI.section == "skins" then
        headL = string.lower(UI.filter or "All") .. " · " .. #wl
        headR = "skins · " .. #sl
    elseif kind then
        headL = UI.section .. " · " .. #wl
        headR = "display as · " .. #sl
    elseif UI.section == "equipped" then
        headR = "loadout · " .. #wl
    else
        headR = "system"
    end
    if not single then setText(UI.leftHead, fit(headL, LEFT_W - 90)) end
    setText(UI.rightHead, fit(headR, (single and CONTENT_W or RIGHT_W) - 90))

    -- primary rows
    local rowX = CX
    local rowW = single and CONTENT_W or LEFT_W
    UI.hoverRow = nil
    for i = 1, ROWS do
        local row = UI.wrows[i]
        local idx = (UI.wpage - 1) * ROWS + i
        local w = wl[idx]
        local hov = UI.hover == row
        row.clickable = true
        row.subOn = false
        row.fn = nil
        row.full = nil
        local txt, mark, sub = "", "", ""
        local markCol = COL.dim
        local chosen = false

        if w then
            if UI.section == "config" then
                local val, fn = "", nil
                if w == "enabled" then
                    val = S.enabled and "on" or "off"
                    fn = function() S.enabled = not S.enabled; S.uiDirty = true end
                elseif w == "favorites only" then
                    val = X.favOnly and "on" or "off"
                    fn = function() X.favOnly = not X.favOnly; UI.spage = 1; S.uiDirty = true end
                elseif w == "clear all overrides" then
                    val = "run"
                    fn = function() clearAll() end
                elseif w == "toggle key" then
                    val = KEYNAMES[CFG.toggleKey] or string.format("0x%02X", CFG.toggleKey)
                elseif w == "offsets" then
                    val = S.offsetsOk and "ok" or "dirty"
                elseif w == "applied picks" then
                    local n = 0
                    for _ in pairs(S.desired) do n += 1 end
                    val = tostring(n)
                else
                    val = tostring(#S.log)
                end
                txt = w
                mark = val
                markCol = fn and COL.bright or COL.text
                row.clickable = fn ~= nil
                row.fn = fn
            elseif UI.section == "equipped" then
                txt = w
                local ap = S.applied[w]
                sub = S.desired[w] or (ap and ap.skin) or ""
                if S.desired[w] then
                    local on = ap and ap.skin == S.desired[w]
                    mark = on and "on" or "wait"
                    markCol = on and COL.bright or COL.warn
                end
                row.subOn = true
                row.fn = function()
                    UI.section = "skins"
                    UI.filter = CATEGORY[w] or "Utility"
                    UI.wsel = w
                    UI.wpage, UI.spage = 1, 1
                    S.uiDirty = true
                end
            else
                txt = w
                chosen = w == sel
                local d = desired[w]
                if d then
                    local on
                    if kind then
                        local rec = S.cos.applied[kind][w]
                        on = rec ~= nil and rec.to == d
                    else
                        local ap = S.applied[w]
                        on = ap and ap.skin == d
                    end
                    mark = on and "on" or "wait"
                    markCol = on and COL.bright or COL.warn
                end
                row.fn = function()
                    UI.wsel = w
                    UI.spage = 1
                    S.uiDirty = true
                end
            end
        end

        layoutRow(row, rowX, rowW, false, row.subOn)
        local pad = (#mark > 0 and (#mark + 1) * CHAR_W or 0)
        if #txt > 0 then
            local t, cut = fitTrunc(txt, row.textW - pad)
            setText(row.tx, t)
            row.full = cut and txt or nil
        else
            setText(row.tx, "")
        end
        setText(row.sub, sub)
        setRight(row.mark, row.right, mark)
        setColor(row.mark, markCol)
        styleRow(row, w ~= nil, hov, chosen, chosen and COL.bright or COL.text)
        if w and hov then UI.hoverRow = row end
    end
    stylePager(UI.wpager, UI.wpage, wpages)

    -- secondary rows (skins / display-as)
    for i = 1, ROWS do
        local row = UI.srows[i]
        local idx = (UI.spage - 1) * ROWS + i
        local s = sl[idx]
        local hov = UI.hover == row or UI.hover == row.starBtn
        row.clickable = true
        row.subOn = false
        row.starOn = s ~= nil
        row.fn = nil
        row.full = nil
        layoutRow(row, RIGHT_X, RIGHT_W, true, false)
        local mark, markCol = "", COL.dim
        if s then
            if sel and desired[sel] == s then
                local on
                if kind then
                    local rec = S.cos.applied[kind][sel]
                    on = rec ~= nil and rec.to == s
                else
                    local ap = S.applied[sel]
                    on = ap and ap.skin == s
                end
                mark = on and "on" or "wait"
                markCol = on and COL.bright or COL.warn
            end
            local t, cut = fitTrunc(s, row.textW - (#mark > 0 and (#mark + 1) * CHAR_W or 0) - 16)
            setText(row.tx, t)
            row.full = cut and s or nil
            setColor(row.star, X.favs[s] and COL.bright or COL.faint)
            row.fn = function()
                local cur = UI.slist[(UI.spage - 1) * ROWS + i]
                if cur and UI.wsel then choose(UI.wsel, cur, false) end
            end
            row.starBtn.fn = function()
                X.toggleFav(UI.slist[(UI.spage - 1) * ROWS + i])
            end
            styleRow(row, true, hov, false, COL.text)
            if hov then UI.hoverRow = row end
        else
            setText(row.tx, "")
            styleRow(row, false, false, false, COL.text)
        end
        setRight(row.mark, row.right, mark)
        setColor(row.mark, markCol)
    end
    stylePager(UI.spager, UI.spage, spages)

    -- page tracks: position within the list, proportional thumb
    local trackH = ROWS * ROW_H
    local function scroll(track, thumb, page, pages, total, x)
        local on = total > ROWS
        setShow(track, on)
        setShow(thumb, on)
        if not on then return end
        local th = math.max(14, trackH * math.min(1, ROWS / total))
        setSize(track, 2, trackH)
        moveItem(track, x, LIST_Y)
        setSize(thumb, 2, th)
        local off = pages > 1 and (page - 1) / (pages - 1) or 0
        moveItem(thumb, x, LIST_Y + off * (trackH - th))
    end
    scroll(UI.wtrack, UI.wthumb, UI.wpage, wpages, #wl, (single and CX + CONTENT_W or CX + LEFT_W) - 5)
    scroll(UI.strack, UI.sthum, UI.spage, spages, #sl, RIGHT_X + RIGHT_W - 5)

    -- empty states
    local lEmpty = #wl == 0
    setShow(UI.emptyL, lEmpty)
    if lEmpty then
        moveItem(UI.emptyL, rowX + rowW * 0.5, BOX_Y + BOX_H * 0.5 - 8)
        local msg = "no matches"
        if UI.section == "equipped" then msg = "no overrides yet" end
        if UI.section == "config" then msg = "" end
        setText(UI.emptyL, msg)
    end
    local rEmpty = (not single) and #sl == 0
    setShow(UI.emptyR, rEmpty)
    if rEmpty then
        moveItem(UI.emptyR, RIGHT_X + RIGHT_W * 0.5, BOX_Y + BOX_H * 0.5 - 8)
        local msg = sel and "no matches" or (kind and ("select a " .. UI.section) or "select a weapon")
        setText(UI.emptyR, msg)
    end

    -- controls
    setShow(UI.enable.fill, S.enabled)
    setColor(UI.enable.tx, S.enabled and COL.black or COL.dim)
    setText(UI.enable.tx, S.enabled and "enabled" or "disabled")

    local qs
    if X.query ~= "" then
        qs = X.query .. (X.focus and "_" or "")
    else
        qs = X.focus and "> _" or "/ search"
    end
    setText(UI.searchTx, fit(qs, 158))
    setColor(UI.searchTx, (X.query ~= "" or X.focus) and COL.bright or COL.dim)
    setColor(UI.searchEdge, X.focus and COL.bright or COL.edge)
    setShow(UI.clearQ.tx, X.query ~= "")
    UI.clearQ.on = X.query ~= ""
    setText(UI.searchCount, tostring(#sl))
    setColor(UI.favBtn.tx, X.favOnly and COL.bright or COL.text)

    -- footer
    setText(UI.status1, fit(S.status or "", STATUS_W))
    local lastLog = nil
    for i = #S.log, 1, -1 do
        local line = S.log[i]
        if not string.find(line, "status: ", 1, true) then
            lastLog = line
            break
        end
    end
    setText(UI.status2, lastLog and fit((string.gsub(lastLog, "^[%d%.]+ ", "")), STATUS_W) or "")
    setShow(UI.dot, S.statusOk)
    setShow(UI.dotRing, not S.statusOk)
    setShow(UI.dotHole, not S.statusOk)
    setColor(UI.dotRing, COL.faint)
    setColor(UI.dot, COL.bright)

    local kn = KEYNAMES[CFG.toggleKey] or string.format("0x%02X", CFG.toggleKey)
    setRight(UI.keyTx, CX + CONTENT_W, kn .. "  toggle")
    local rc = 0
    for _ in pairs(S.retry) do rc += 1 end
    setRight(UI.retryTx, CX + CONTENT_W, rc > 0 and (rc .. " retry") or "")
    setColor(UI.retryTx, rc > 0 and COL.bright or COL.faint)

    -- rail session
    setRight(UI.sesOff, RAIL_W - 14, S.offsetsOk and "ok" or "dirty")
    setColor(UI.sesOff, S.offsetsOk and COL.text or COL.bright)
    local picks = 0
    for _ in pairs(S.desired) do picks += 1 end
    setRight(UI.sesPick, RAIL_W - 14, tostring(picks))
    setRight(UI.sesKey, RAIL_W - 14, kn)

    for i = 1, #UI.boxed do
        local b = UI.boxed[i]
        local hov = UI.hover == b
        setColor(b.sq, hov and COL.btnHover or COL.btn)
        setColor(b.tx, hov and COL.bright or COL.text)
    end
end

------------------------------------------------------------
-- place + smooth open alpha
------------------------------------------------------------
local function placeUI()
    local moved = UI.moved
    UI.moved = false
    local alpha = UI.openAlpha or 1
    -- snap the window origin and every item to whole pixels: a Drawing text or
    -- square landing on a .5 coordinate gets resampled and reads as blurry
    local bx = math.floor(UI.x + 0.5)
    local by = math.floor(UI.y + 0.5)
    for i = 1, #UI.items do
        local it = UI.items[i]
        local vis = (UI.open or (UI.openAlpha and UI.openAlpha > 0.02)) and it.show
        if vis and (moved or not it.placed) then
            it.d.Position = Vector2.new(bx + math.floor(it.rx + 0.5), by + math.floor(it.ry + 0.5))
            it.placed = true
        elseif moved then
            it.placed = false
        end
        local wantVis = vis and alpha > 0.02
        if wantVis ~= it.vis then
            it.vis = wantVis
            it.d.Visible = wantVis
        end
        if wantVis then
            local ta = alpha * (it.op or 1)
            if it.alpha ~= ta then
                it.alpha = ta
                pcall(function() it.d.Transparency = ta end)
            end
        end
    end
end

------------------------------------------------------------
-- uiLoop
------------------------------------------------------------
local function uiLoop()
    local mouse = nil
    local prevDown = false
    local prevKeys = {}
    local dragging, dox, doy = false, 0, 0
    local vx, vy, vAt = 0, 0, -10
    local refreshAt = 0
    local lastT = os.clock()
    local order = { "skins", "charms", "finishers", "equipped", "config" }

    local function edge(vk)
        local d = iskeypressed(vk) == true
        local e = d and not prevKeys[vk]
        prevKeys[vk] = d
        return e
    end

    while S.running and not S.dead do
        local ok, err = pcall(function()
            if not mouse then
                local lp = Players.LocalPlayer
                mouse = lp and lp:GetMouse()
                if not mouse then return end
            end
            local now = os.clock()
            local dt = math.clamp(now - lastT, 0.001, 0.05)
            lastT = now

            local active = isrbxactive() == true
            local toggled = edge(CFG.toggleKey)
            if toggled and active then
                UI.targetOpen = not UI.targetOpen
                UI.open = UI.targetOpen
                X.focus = false
                S.uiDirty = true
            end

            local targetA = UI.targetOpen and 1 or 0
            UI.openAlpha = lerp(UI.openAlpha or targetA, targetA, 0.16)
            if UI.openAlpha < 0.02 then UI.open = false elseif UI.openAlpha > 0.5 then UI.open = true end

            local mdown = ismouse1pressed() == true
            local mx, my = mouse.X or 0, mouse.Y or 0
            local mxL, myL = mx - UI.x, my - UI.y
            local mIn = mxL >= 0 and mxL <= WIN_W and myL >= 0 and myL <= WIN_H
            local hover = nil
            local locked = false

            if UI.open and active and UI.openAlpha > 0.4 then
                if now - vAt > 1 then
                    vAt = now
                    local cam = workspace.CurrentCamera
                    local vs = cam and cam.ViewportSize
                    if vs then vx, vy = vs.X, vs.Y end
                end
                locked = math.abs(mx - vx / 2) < 1.5 and math.abs(my - vy / 2) < 1.5
                local lx, ly = mxL, myL

                if not locked and not dragging then
                    for i = 1, #UI.buttons do
                        local b = UI.buttons[i]
                        if b.on and lx >= b.rx and lx < b.rx + b.w and ly >= b.ry and ly < b.ry + b.h then
                            hover = b
                            break
                        end
                    end
                end

                if X.focus then
                    local before = X.query
                    for vk = 0x41, 0x5A do
                        if edge(vk) and #X.query < SEARCH_MAX then
                            local up = iskeypressed(0x10) or iskeypressed(0xA0)
                            X.query = X.query .. string.char(up and vk or (vk + 32))
                        end
                    end
                    for vk = 0x30, 0x39 do
                        if edge(vk) and #X.query < SEARCH_MAX then
                            X.query = X.query .. string.char(vk)
                        end
                    end
                    if edge(0x20) and #X.query < SEARCH_MAX then X.query = X.query .. " " end
                    if edge(0x08) and #X.query > 0 then X.query = string.sub(X.query, 1, -2) end
                    if edge(0x1B) then X.focus = false end
                    if X.query ~= before then
                        S.uiDirty = true
                        UI.spage = 1
                    end
                else
                    if edge(0x09) then
                        local cur = 1
                        for i = 1, #order do
                            if order[i] == UI.section then cur = i end
                        end
                        local back = iskeypressed(0x10) or iskeypressed(0xA0)
                        local nxt = cur + (back and -1 or 1)
                        if nxt < 1 then nxt = #order end
                        if nxt > #order then nxt = 1 end
                        LAY.goto(order[nxt])
                    end
                    for vk = 0x31, 0x38 do
                        if edge(vk) and UI.section == "skins" then
                            local idx = vk - 0x30
                            if TABS[idx] then
                                UI.filter = TABS[idx]
                                UI.wpage = 1
                                UI.spage = 1
                                S.uiDirty = true
                            end
                        end
                    end
                    if edge(0x1B) then
                        UI.targetOpen = false
                        UI.open = false
                        S.uiDirty = true
                    end
                end

                if mdown and not prevDown then
                    if X.focus and hover ~= UI.search then
                        X.focus = false
                        S.uiDirty = true
                    end
                    if hover then
                        hover.fn()
                    elseif lx >= 0 and lx <= WIN_W and (ly <= 34 or (lx < RAIL_W and ly < 62)) then
                        dragging = true
                        dox, doy = lx, ly
                    end
                end
                if dragging then
                    if mdown and not locked then
                        local nx, ny = mx - dox, my - doy
                        if nx ~= UI.x or ny ~= UI.y then
                            UI.x, UI.y = nx, ny
                            UI.moved = true
                        end
                    else
                        dragging = false
                        pcall(writefile, CFG.dir .. "/ui.txt", string.format("%d,%d", math.floor(UI.x), math.floor(UI.y)))
                    end
                end
            else
                dragging = false
            end
            prevDown = mdown
            if hover ~= UI.hover then
                UI.hover = hover
                S.uiDirty = true
            end

            if UI.open and (S.uiDirty or now - refreshAt > 0.45) then
                refreshAt = now
                refreshUI()
            end

            -- tooltip for names the row had to clip
            local row = UI.hoverRow
            local tipOn = UI.open and row ~= nil and row.full ~= nil and UI.hover == row
            setShow(UI.tipEdge, tipOn)
            setShow(UI.tipBg, tipOn)
            setShow(UI.tipTx, tipOn)
            if tipOn then
                local tw = math.min(#row.full * 6 + 20, 360)
                local tx = math.clamp(mxL + 16, 4, math.max(4, WIN_W - tw - 4))
                local ty = math.clamp(myL + 18, 4, WIN_H - 28)
                setSize(UI.tipEdge, tw, 22)
                moveItem(UI.tipEdge, tx, ty)
                setSize(UI.tipBg, tw - 2, 20)
                moveItem(UI.tipBg, tx + 1, ty + 1)
                setText(UI.tipTx, fit(row.full, tw - 16))
                moveItem(UI.tipTx, tx + 8, ty + 4)
            end

            -- tab indicator slides, never jumps
            UI.indX = lerp(UI.indX, UI.indTX, 0.3)
            UI.indW = lerp(UI.indW, UI.indTW, 0.3)
            setSize(UI.tabInd, UI.indW, 2)
            moveItem(UI.tabInd, UI.indX, IND_Y)

            Part.update(dt, UI.openAlpha or 0, mxL, myL, mIn)
            placeUI()
            tickNotifs()
        end)
        if not ok then log("ui error: %s", tostring(err)) end
        task.wait(0.016)
    end

    for _, n in ipairs(Notifs) do
        for _, it in ipairs(n.bag) do pcall(function() it.d:Remove() end) end
    end
    Part.remove()
end

_G.RivalsSkins = {
    state = S,
    pick = pick,
    pickCos = pickCos,
    clearAll = clearAll,
    stop = function()
        S.stopReq = true
        if not S.inTick then finalize() end
    end,
}

UI.open = CFG.startOpen

task.spawn(function()
    local waited = 0
    while PREV and PREV.state and not PREV.state.dead and waited < 60 do
        task.wait(0.1)
        waited += 0.1
    end
    PREV = nil
    pcall(makefolder, CFG.dir)
    loadPicks()
    loadCos()
    pcall(X.loadAll)
    while S.running and not S.stopReq do
        S.inTick = true
        sliceAt = os.clock()
        local ok, err = pcall(tick)
        S.inTick = false
        if not ok then
            log("error: %s", tostring(err))
            setStatus(false, "error - rescanning")
            S.root = nil
            S.offsetsOk = false
        end
        if S.stopReq then break end
        task.wait(0.1)
    end
    finalize()
end)

task.spawn(function()
    local ok, err = pcall(buildUI)
    if not ok then
        log("ui build failed: %s", tostring(err))
        return
    end
    uiLoop()
end)

_G.R1K0V_Skins = _G.RivalsSkins

