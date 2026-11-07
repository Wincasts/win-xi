-- Zone objects drawn out by their size (/vis small, /vis census). Pure: touches memory only through the
-- mem interface it is handed (find, read, write, write_float, write_u32, read_u32, read_float, alloc), so
-- the check can drive it over a table of bytes without the game.
--
-- Each zone object carries a flag (+0x0B) and, when it is set, a draw range of its own, squared, at +0xD0:
-- short for grass, small rocks and props, long for trees and buildings. The client draws it while
--
--     distance^2 < scale x range^2          scale at [renderer+0x39428], objects^2 under vis
--
-- so vis's objects setting stretches every range alike. Here each comparison's scale x range^2 goes through a
-- stub that also multiplies by f(range^2): 1 for objects whose stock range is TO yards or more, Fs =
-- (small / objects)^2 for those of FROM or less, a straight blend between, so big things keep the full
-- distance and a tuft of grass comes out only as far as small says. The comparisons are at five sites,
--
--     fld dword [base+0x39428]       D9 8x 28 94 03 00
--     (mov edx, eax)                 8B D0               the first site only
--     fmul dword [reg+0xD0]          D8 8x D0 00 00 00
--
-- each becoming a call to its stub and nops. The stub copies the site's own fld, loads the range^2 itself
-- (fld dword [reg+0xD0]: the fmul's modrm less 8), works out f with fcomi and fcmov (P6), multiplies, and
-- returns with scale x range^2 x f where the site's fmul left scale x range^2. Before that, while the census
-- counter is below CENSUS_MAX, it stores the range^2 and the distance^2 (the x87 top at the site) as a pair
-- and counts one: /vis census sets the counter to 0 for one frame and reads what was stored.
--
-- Past the fog (/vis fogcut): an object smaller than BIG yalms across (its bounds' diagonal, +0xF4 to
-- +0x100) is then kept to fogcut x the fog's end, where the fog is full and it would be drawn in the fog's
-- colour alone: the stub ends with min(that^2, the reach so far). The fog's end is the world's as lens reads
-- it each frame from the world shaders (c9.z, the fog the zone objects are drawn with too, in a capture), put at
-- FOGEND once a frame by vis (M.setFog); 0 without lens. The client's own fog fields were not found reliably (it
-- works the fog out only as it changes, and +0x3933C of the renderer the stubs see held 0). A fog end outside
-- FOG_LEAST to FOG_MOST (or not a number) cuts nothing; MARGIN is far off while fogcut is 0.
--
-- The allocation: A (range^2 where the blend starts), K (1 / its span), Fs, D (1 - Fs), the census counter,
-- FOG_LEAST, FOG_MOST, MARGIN, BIG^2, padding to 48, five stubs of STUB_SIZE, then the census records
-- (range^2, distance^2, size^2, the fog's end). Left allocated at unload: a render thread may be inside a stub.
local M = {}

local floor = math.floor

M.PATTERNS = {
    { hex = 'D985289403008BD0D88AD0000000', size = 14, mov = true },   -- fld [ebp+0x39428]; mov edx, eax; fmul [edx+0xD0]
    { hex = 'D98528940300D889D0000000', size = 12 },                   -- fld [ebp+0x39428]; fmul [ecx+0xD0]
    { hex = 'D98128940300D88FD0000000', size = 12 },                   -- fld [ecx+0x39428]; fmul [edi+0xD0]
    { hex = 'D98628940300D889D0000000', size = 12 },                   -- fld [esi+0x39428]; fmul [ecx+0xD0]
    { hex = 'D98628940300D88DD0000000', size = 12 },                   -- fld [esi+0x39428]; fmul [ebp+0xD0]
}

M.FROM, M.TO = 20, 50          -- stock ranges (yalms): small at FROM or less, objects at TO or more
M.A_OFFSET, M.K_OFFSET, M.FS_OFFSET, M.D_OFFSET, M.COUNT_OFFSET = 0, 4, 8, 12, 16
M.LEAST_OFFSET, M.MOST_OFFSET, M.MARGIN_OFFSET, M.BIG2_OFFSET, M.FOGEND_OFFSET = 20, 24, 28, 32, 36
M.GRASS2_OFFSET, M.GRASSR2_OFFSET = 40, 44   -- /vis grass: the size^2 under which an object is grass, its reach^2
M.FAR = 1.0e9                  -- MARGIN while fogcut is 0: nothing cut
M.FOG_LEAST, M.FOG_MOST = 20, 20000   -- a fog end outside these (or not a number) is not believed: nothing cut
M.BIG = 40                     -- yalms across: an object this big or bigger is never cut at the fog (a silhouette)
M.STUBS_OFFSET = 48
M.STUB_SIZE = 384   -- 320 until the grass cut (2026-11-07)
M.CENSUS_MAX = 16384
M.CENSUS_OFFSET = M.STUBS_OFFSET + #M.PATTERNS * M.STUB_SIZE
M.RECORD = 16                  -- a census record: range^2, distance^2, size^2 (the bounds' diagonal), padding
M.ALLOC_SIZE = M.CENSUS_OFFSET + M.CENSUS_MAX * M.RECORD

local function le32(v)
    v = v % 4294967296
    return { v % 256, floor(v / 256) % 256, floor(v / 65536) % 256, floor(v / 16777216) % 256 }
end
M.le32 = le32
function M.rel32(from, to) return le32(to - (from + 5)) end

local function fromHex(hex)
    local t = {}
    for i = 1, #hex, 2 do t[#t + 1] = tonumber(hex:sub(i, i + 1), 16) end
    return t
end

function M.stubAddress(base, slot) return base + M.STUBS_OFFSET + (slot - 1) * M.STUB_SIZE end

-- The stub for a site at stubAddr, the allocation at base, from the site's original bytes.
function M.stubBytes(stubAddr, base, site)
    local b, out = site.bytes, {}
    local function emit(t) for _, v in ipairs(t) do out[#out + 1] = v end end
    local function abs(off) return le32(base + off) end
    local fmul = site.mov and 9 or 7                  -- the fmul's first byte in the site (1-based)
    local fldRange = { 0xD9, b[fmul + 1] - 8, b[fmul + 2], b[fmul + 3], b[fmul + 4], b[fmul + 5] }   -- fld dword [reg+0xD0]
    local modrm = b[fmul + 1] - 8                     -- [reg+disp32] with fld's /0; fsub's /4 adds 0x20
    local function at(op, extra, disp) local d = le32(disp) return { op, modrm + extra, d[1], d[2], d[3], d[4] } end
    local count, buf, buf4, buf8, buf12 = abs(M.COUNT_OFFSET), abs(M.CENSUS_OFFSET), abs(M.CENSUS_OFFSET + 4), abs(M.CENSUS_OFFSET + 8), abs(M.CENSUS_OFFSET + 12)
    local fogAt = abs(M.FOGEND_OFFSET)
    local fldFog = { 0xD9, 0x05, fogAt[1], fogAt[2], fogAt[3], fogAt[4] }   -- fld dword [FOGEND]
    local max = le32(M.CENSUS_MAX)
    if site.mov then emit({ 0x8B, 0xD0 }) end         -- mov edx, eax
    -- the census: range^2 and distance^2 stored while the counter is below CENSUS_MAX
    emit({ 0x50 })                                    -- push eax
    emit({ 0xA1, count[1], count[2], count[3], count[4] })               -- mov eax, [count]
    emit({ 0x3D, max[1], max[2], max[3], max[4] })                       -- cmp eax, CENSUS_MAX
    local skipAt = #out + 1
    emit({ 0x73, 0x00 })                                                 -- jae past the record (filled in below)
    local from = #out
    emit({ 0x01, 0xC0 })                                                 -- add eax, eax   (records of 16: eax*2*8)
    emit(fldRange)                                                       -- fld dword [reg+0xD0]   r2, d2
    emit({ 0xD9, 0x1C, 0xC5, buf[1], buf[2], buf[3], buf[4] })           -- fstp dword [buf+eax*8]  d2
    emit({ 0xD9, 0x14, 0xC5, buf4[1], buf4[2], buf4[3], buf4[4] })       -- fst dword [buf+4+eax*8]
    -- the bounds' diagonal squared: (+0x100 - +0xF4)^2 + (+0x104 - +0xF8)^2 + (+0x108 - +0xFC)^2
    local function size2()
        emit(at(0xD9, 0x00, 0x100)) emit(at(0xD8, 0x20, 0xF4)) emit({ 0xD8, 0xC8 })   -- fld [r+0x100]; fsub [r+0xF4]; fmul st0, st0
        emit(at(0xD9, 0x00, 0x104)) emit(at(0xD8, 0x20, 0xF8)) emit({ 0xD8, 0xC8 })
        emit({ 0xDE, 0xC1 })                                             -- faddp st1
        emit(at(0xD9, 0x00, 0x108)) emit(at(0xD8, 0x20, 0xFC)) emit({ 0xD8, 0xC8 })
        emit({ 0xDE, 0xC1 })                                             -- faddp st1      size2, ...
    end
    size2()                                                              -- size2, d2
    emit({ 0xD9, 0x1C, 0xC5, buf8[1], buf8[2], buf8[3], buf8[4] })       -- fstp dword [buf+8+eax*8]  d2
    emit(fldFog)                                                         -- fld dword [FOGEND]  e, d2
    emit({ 0xD9, 0x1C, 0xC5, buf12[1], buf12[2], buf12[3], buf12[4] })   -- fstp dword [buf+12+eax*8] d2
    emit({ 0xFF, 0x05, count[1], count[2], count[3], count[4] })         -- inc dword [count]
    out[skipAt + 1] = #out - from                                        -- the jae's distance
    emit({ 0x58 })                                                       -- pop eax
    -- scale x range^2 x f(range^2)
    emit({ b[1], b[2], b[3], b[4], b[5], b[6] })      -- fld dword [base+0x39428]   s, d2
    emit(fldRange)                                    -- fld dword [reg+0xD0]       r2, s, d2
    local A, K, D, Fs = abs(M.A_OFFSET), abs(M.K_OFFSET), abs(M.D_OFFSET), abs(M.FS_OFFSET)
    emit({ 0xD9, 0xC0 })                              -- fld st0                     r2, r2, s, d2
    emit({ 0xD8, 0x25, A[1], A[2], A[3], A[4] })      -- fsub dword [A]
    emit({ 0xD8, 0x0D, K[1], K[2], K[3], K[4] })      -- fmul dword [K]              t, r2, s, d2
    emit({ 0xD9, 0xEE })                              -- fldz                        0, t, ...
    emit({ 0xDB, 0xF1 })                              -- fcomi st0, st1
    emit({ 0xDA, 0xC1 })                              -- fcmovb st0, st1             (0 < t: t)
    emit({ 0xDD, 0xD9 })                              -- fstp st1                    max(0, t), r2, s, d2
    emit({ 0xD9, 0xE8 })                              -- fld1
    emit({ 0xDB, 0xF1 })                              -- fcomi st0, st1
    emit({ 0xDB, 0xC1 })                              -- fcmovnb st0, st1            (1 >= m: m)
    emit({ 0xDD, 0xD9 })                              -- fstp st1                    c, r2, s, d2
    emit({ 0xD8, 0x0D, D[1], D[2], D[3], D[4] })      -- fmul dword [D]
    emit({ 0xD8, 0x05, Fs[1], Fs[2], Fs[3], Fs[4] })  -- fadd dword [Fs]             f, r2, s, d2
    emit({ 0xDE, 0xC9 })                              -- fmulp st1                   f r2, s, d2
    emit({ 0xDE, 0xC9 })                              -- fmulp st1                   T = s r2 f, d2
    -- grass (/vis grass): an object smaller than GRASS across (its bounds' diagonal) kept within GRASSREACH, 0
    -- for not drawn at all. Grass is not told by its stock range: in East Sarutabaruta nearly every object's is
    -- 60 yalms or more (census, 2026-11-07), so small reached none of it; its tufts are the 2 to 5 yalm ones.
    local grass2, grassR2 = abs(M.GRASS2_OFFSET), abs(M.GRASSR2_OFFSET)
    emit({ 0xD9, 0x05, grass2[1], grass2[2], grass2[3], grass2[4] })     -- fld dword [GRASS2]     G, T, d2
    size2()                                                              -- size2, G, T, d2
    emit({ 0xDF, 0xF1 })                              -- fcomip st0, st1             (CF: size2 < G) G, T, d2
    emit({ 0xDD, 0xD8 })                              -- fstp st0                    T, d2
    emit({ 0x73, 0x00 })                              -- jae past                    (not grass: as it is)
    local skipGrass = #out
    emit({ 0xD9, 0x05, grassR2[1], grassR2[2], grassR2[3], grassR2[4] }) -- fld dword [GRASSR2]    g, T, d2
    emit({ 0xDB, 0xF1 })                              -- fcomi st0, st1
    emit({ 0xDB, 0xC1 })                              -- fcmovnb st0, st1            (g >= T: T)
    emit({ 0xDD, 0xD9 })                              -- fstp st1                    min, d2
    out[skipGrass] = #out - skipGrass
    -- past the fog: an object smaller than BIG kept within (fog end x MARGIN)^2, the fog end believed
    local big2, margin, least, most = abs(M.BIG2_OFFSET), abs(M.MARGIN_OFFSET), abs(M.LEAST_OFFSET), abs(M.MOST_OFFSET)
    emit({ 0xD9, 0x05, big2[1], big2[2], big2[3], big2[4] })             -- fld dword [BIG2]       B, T, d2
    size2()                                                              -- size2, B, T, d2
    emit({ 0xDF, 0xF1 })                              -- fcomip st0, st1             (CF: size2 < B) B, T, d2
    emit({ 0xDD, 0xD8 })                              -- fstp st0                    T, d2
    local jumps = {}                                  -- rel8 jumps to the end (ret), filled in below
    local function jumpEnd(op) emit({ op, 0x00 }) jumps[#jumps + 1] = #out end
    local drops = {}                                  -- rel8 jumps to the drop (fstp st0, then ret)
    local function jumpDrop(op) emit({ op, 0x00 }) drops[#drops + 1] = #out end
    jumpEnd(0x73)                                     -- jae end                     (a big one: kept)
    emit(fldFog)                                      -- fld dword [FOGEND]           e, T, d2
    emit({ 0xD9, 0x05, least[1], least[2], least[3], least[4] })         -- fld dword [LEAST]      l, e, T, d2
    emit({ 0xDF, 0xF1 })                              -- fcomip st0, st1             e, T, d2
    jumpDrop(0x7A)                                    -- jp drop                     (not a number)
    jumpDrop(0x73)                                    -- jae drop                    (l >= e)
    emit({ 0xD9, 0x05, most[1], most[2], most[3], most[4] })             -- fld dword [MOST]       M, e, T, d2
    emit({ 0xDF, 0xF1 })                              -- fcomip st0, st1             e, T, d2
    jumpDrop(0x72)                                    -- jb drop                     (M < e)
    emit({ 0xD8, 0x0D, margin[1], margin[2], margin[3], margin[4] })     -- fmul dword [MARGIN]
    emit({ 0xD8, 0xC8 })                              -- fmul st0, st0               cap2, T, d2
    emit({ 0xDB, 0xF1 })                              -- fcomi st0, st1
    emit({ 0xDB, 0xC1 })                              -- fcmovnb st0, st1            (cap2 >= T: T)
    emit({ 0xDD, 0xD9 })                              -- fstp st1                    min, d2
    jumpEnd(0xEB)                                     -- jmp end
    local drop = #out
    emit({ 0xDD, 0xD8 })                              -- drop: fstp st0              T, d2
    local finish = #out
    emit({ 0xC3 })                                    -- end: ret
    for _, j in ipairs(jumps) do out[j] = finish - j end
    for _, j in ipairs(drops) do out[j] = drop - j end
    assert(#out <= M.STUB_SIZE, 'reach: stub too long')
    return out
end

-- The bytes that replace a site: the call to its stub, then nops to the site's length.
function M.siteBytes(siteAddr, stubAddr, size)
    local r = M.rel32(siteAddr, stubAddr)
    local t = { 0xE8, r[1], r[2], r[3], r[4] }
    for _ = 6, size do t[#t + 1] = 0x90 end
    return t
end

-- The five sites, each with its address and original bytes (missing counted), each keeping its slot.
function M.find(mem)
    local state = { sites = {}, missing = 0 }
    for i, p in ipairs(M.PATTERNS) do
        local addr = mem.find(p.hex) or 0
        if addr ~= 0 then
            local bytes = mem.read(addr, p.size)
            local want = fromHex(p.hex)
            local same = #bytes == #want
            for j = 1, #want do if bytes[j] ~= want[j] then same = false end end
            if same then
                state.sites[#state.sites + 1] = { slot = i, address = addr, bytes = bytes, size = p.size, mov = p.mov == true }
            else
                state.missing = state.missing + 1
            end
        else
            state.missing = state.missing + 1
        end
    end
    return state
end

-- A, K, Fs and D for small and objects (each n times stock): f is 1 at TO yalms of stock range and above,
-- (small / objects)^2 at FROM and below (never above 1: small only brings things in).
function M.values(small, objects)
    local fs = 1
    if small ~= nil and small > 0 and objects ~= nil and objects > 0 then fs = math.min(1, (small / objects) ^ 2) end
    local a, b = M.FROM * M.FROM, M.TO * M.TO
    return { a = a, k = 1 / (b - a), fs = fs, d = 1 - fs }
end

-- f for a stock range^2 r2, as the stub works it out.
function M.factor(v, r2)
    local t = (r2 - v.a) * v.k
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    return v.fs + v.d * t
end

-- Writes the values (f = 1 to start), the census counter (idle) and every found site's stub into the
-- allocation at base, then redirects each site to its stub: stub and values in place before the call that
-- reaches them. Answers how many sites are patched.
function M.install(mem, state, base)
    if base == nil or base == 0 then return 0 end
    state.base = base
    if not state.written then
        mem.write_float(base + M.LEAST_OFFSET, M.FOG_LEAST)
        mem.write_float(base + M.MOST_OFFSET, M.FOG_MOST)
        mem.write_float(base + M.BIG2_OFFSET, M.BIG * M.BIG)
        mem.write_float(base + M.FOGEND_OFFSET, 0)
        mem.write_float(base + M.GRASS2_OFFSET, 0)
        mem.write_float(base + M.GRASSR2_OFFSET, 0)
        M.set(mem, state, 0, 1, 0)
        mem.write_u32(base + M.COUNT_OFFSET, M.CENSUS_MAX)
        state.written = true
    end
    local patched = 0
    for _, site in ipairs(state.sites) do
        if not site.patched then
            site.stub = M.stubAddress(base, site.slot)
            if mem.write(site.stub, M.stubBytes(site.stub, base, site))
                and mem.write(site.address, M.siteBytes(site.address, site.stub, site.size)) then
                site.patched = true
            end
        end
        if site.patched then patched = patched + 1 end
    end
    state.patched = patched
    return patched
end

-- The small, objects and fogcut settings into the values the stubs read. Answers the values, or nil before install.
function M.set(mem, state, small, objects, fogcut)
    local v = M.values(small, objects)
    v.margin = (fogcut ~= nil and fogcut > 0) and fogcut or nil
    state.values = v
    if not state.base then return nil end
    mem.write_float(state.base + M.MARGIN_OFFSET, v.margin or M.FAR)
    mem.write_float(state.base + M.A_OFFSET, v.a)
    mem.write_float(state.base + M.K_OFFSET, v.k)
    mem.write_float(state.base + M.FS_OFFSET, v.fs)
    mem.write_float(state.base + M.D_OFFSET, v.d)
    return v
end

-- Grass (/vis grass): objects smaller than size yalms across kept within reach yalms (0: not drawn at all);
-- size 0 for none. Kept on the values too, for the census.
function M.setGrass(mem, state, size, reach)
    local g2 = (size ~= nil and size > 0) and size * size or 0
    local r2 = (reach ~= nil and reach > 0) and reach * reach or 0
    if state.values then state.values.grass2, state.values.grassR2 = g2, r2 end
    if not state.base then return end
    mem.write_float(state.base + M.GRASS2_OFFSET, g2)
    mem.write_float(state.base + M.GRASSR2_OFFSET, r2)
end

-- Only the margin (fogcut's, as /vis target moves it): nil or 0 for none (nothing cut).
function M.setMargin(mem, state, margin)
    if not state.base then return nil end
    if state.values then state.values.margin = (margin ~= nil and margin > 0) and margin or nil end
    mem.write_float(state.base + M.MARGIN_OFFSET, (margin ~= nil and margin > 0) and margin or M.FAR)
    return margin
end

-- The fog's end for the stubs (lens's, once a frame), 0 or nil for none. Answers what was written.
function M.setFog(mem, state, fogEnd)
    if not state.base then return nil end
    local e = (fogEnd ~= nil and fogEnd == fogEnd and fogEnd > 0) and fogEnd or 0
    if e ~= state.fogWritten then mem.write_float(state.base + M.FOGEND_OFFSET, e); state.fogWritten = e end
    return e
end

-- The census: begin (the counter to 0, so the stubs record), then read (the pairs recorded, and the
-- counter back to idle).
function M.censusBegin(mem, state)
    if not state.base then return false end
    mem.write_u32(state.base + M.COUNT_OFFSET, 0)
    return true
end
function M.censusRead(mem, state)
    if not state.base then return nil end
    local n = mem.read_u32(state.base + M.COUNT_OFFSET)
    mem.write_u32(state.base + M.COUNT_OFFSET, M.CENSUS_MAX)
    if n > M.CENSUS_MAX then n = M.CENSUS_MAX end
    local pairs = {}
    for i = 0, n - 1 do
        local at = state.base + M.CENSUS_OFFSET + i * M.RECORD
        pairs[#pairs + 1] = { r2 = mem.read_float(at), d2 = mem.read_float(at + 4), s2 = mem.read_float(at + 8), fog = mem.read_float(at + 12) }
    end
    return pairs, n >= M.CENSUS_MAX
end

-- The census as rows by stock range: tested, within reach at stock (d2 < r2), as now (scale x f), and with
-- objects alone (scale): what the small setting leaves out. scale is objects^2.
M.BUCKETS = { 10, 20, 35, 60, 100, math.huge }
function M.tally(pairs, v, scale)
    local rows = {}
    for i, top in ipairs(M.BUCKETS) do rows[i] = { top = top, tested = 0, stock = 0, now = 0, full = 0 } end
    for _, p in ipairs(pairs) do
        local r = math.sqrt(math.max(p.r2, 0))
        local row
        for i, top in ipairs(M.BUCKETS) do if r < top then row = rows[i] break end end
        row.tested = row.tested + 1
        if p.d2 < p.r2 then row.stock = row.stock + 1 end
        if M.reached(p, v, scale) then row.now = row.now + 1 end
        if p.d2 < scale * p.r2 then row.full = row.full + 1 end
    end
    return rows
end

-- The objects within reach as now (scale x f), counted by their distance (rows, yalms) and size (columns,
-- the bounds' diagonal in yalms).
M.DISTANCES = { 50, 100, 200, 300, 400, 600, math.huge }
M.SIZES = { 2, 5, 10, 20, 50, math.huge }
-- The fog's end the stubs believe, or nil (outside FOG_LEAST to FOG_MOST, or not a number).
function M.believed(e) return (e ~= nil and e == e and e > M.FOG_LEAST and e <= M.FOG_MOST) and e or nil end
-- Whether a census record is within reach as the stubs have it: scale x range^2 x f, and for one smaller
-- than BIG, within (its fog end x margin)^2 when fogcut is on and that end is believed.
function M.reached(p, v, scale)
    local t = scale * p.r2 * M.factor(v, p.r2)
    if v.grass2 and v.grass2 > 0 and (p.s2 or 0) < v.grass2 then t = math.min(t, v.grassR2 or 0) end
    local e = M.believed(p.fog)
    if v.margin and e and (p.s2 or 0) < M.BIG * M.BIG then t = math.min(t, (e * v.margin) ^ 2) end
    return p.d2 < t
end
-- The census's fog end: the most recorded (they are one value, read at each test).
function M.censusFog(pairs)
    local most
    for _, p in ipairs(pairs) do if p.fog and p.fog == p.fog and (most == nil or p.fog > most) then most = p.fog end end
    return most
end
function M.grid(pairs, v, scale)
    local grid = {}
    for i = 1, #M.DISTANCES do grid[i] = {} for j = 1, #M.SIZES do grid[i][j] = 0 end end
    local function band(list, x) for i, top in ipairs(list) do if x < top then return i end end return #list end
    for _, p in ipairs(pairs) do
        if M.reached(p, v, scale) then
            local i = band(M.DISTANCES, math.sqrt(math.max(p.d2, 0)))
            local j = band(M.SIZES, math.sqrt(math.max(p.s2 or 0, 0)))
            grid[i][j] = grid[i][j] + 1
        end
    end
    return grid
end

-- Every patched site's original bytes back; the stubs stay. Answers how many were restored.
function M.restore(mem, state)
    local restored = 0
    for _, site in ipairs(state.sites or {}) do
        if site.patched and mem.write(site.address, site.bytes) then
            site.patched = false
            restored = restored + 1
        end
    end
    local left = 0
    for _, site in ipairs(state.sites or {}) do if site.patched then left = left + 1 end end
    state.patched = left
    return restored
end

return M
