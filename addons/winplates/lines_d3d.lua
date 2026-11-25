-- Target Lines' Direct3D 8 backend: where the lines' geometry (lines_draw.lua) is handed to the device.
-- lines_draw builds every line as screen-space triangle strips and asks this for the camera and the
-- screen's size, on any frame the world's backend (lines_layer.lua, namehook's layers) cannot take them:
-- then the lines are drawn over the finished frame, over the game's menus and the chat too.
--
--   backend.Open()        whether there is a device to draw with. The first time there is one, its
--                         viewport is read (the resolution cannot change in a session), the picture
--                         (assets\lines\glow.png) is loaded and what the frame needs is made; a failure
--                         there leaves the backend broken, false from then on and never asked again of
--                         the device. Until a device exists it is false and asks again next frame
--   backend.Camera(m)     m (16 doubles) set to the view times the projection as the device has them
--                         now, row vectors (clip = [x, y, z, 1] * m); false if they cannot be read
--   backend.Size()        the viewport's width and height, in pixels
--   backend.Submit(vertices, count, occlude)
--                         draws count vertices (a strip, 28 bytes each: x, y, z, 1/w, ARGB, u, v) from
--                         the float array given. The first in a frame saves every state it changes and
--                         sets them: the depth test (less or equal) only with occlude, no depth writes,
--                         ordinary alpha blending, no culling, lighting, fog, alpha or stencil test,
--                         shaders off, the picture on stage 0 (colour + grey - colour x grey, alpha times
--                         alpha), stage 1 off
--   backend.Close()       puts back every state Submit changed, the stage 0 picture, the vertex and pixel
--                         shaders and stream 0 (which DrawPrimitiveUP clears) included, and ends the
--                         scene if it began one. Nothing happens when nothing was submitted
--   backend.Fog()         the device's fog colour (0xRRGGBB), start and end as the game last set them, or
--                         nil where they cannot be read
--   backend.TextureAddress()
--                         the picture's address once loaded (0 before), which the world's backend
--                         (lines_layer.lua) has namehook draw its strip with
--   backend.LoadTexture(device, path), backend.Release(object)
--                         fields so the checks can stand in for D3DX and for COM's Release
--
-- Cost: nothing at all until the first frame with a line. Then each frame two transforms read, and,
-- only when something is drawn, about 30 states read and set and put back, and one DrawPrimitiveUP per
-- 4096 vertices. Nothing is made a frame: the device's functions, the arrays the device writes into and
-- the picture are kept from the first frame on.
local ffi = require('ffi');
local d3d8 = require('d3d8');

local backend = {};

local FVF = 0x144;                -- D3DFVF_XYZRHW | D3DFVF_DIFFUSE | D3DFVF_TEX1
local STRIDE = 28;
local TRIANGLESTRIP = 5;          -- D3DPT_TRIANGLESTRIP
local VIEW, PROJECTION = 2, 3;    -- D3DTS_VIEW, D3DTS_PROJECTION

-- The render states set while the lines draw, each with its value (ZENABLE's is the occlude switch's)
local ZENABLE = 7;
local renderStates = {
    { 7, 0 },       -- D3DRS_ZENABLE
    { 23, 4 },      -- D3DRS_ZFUNC: less or equal
    { 14, 0 },      -- D3DRS_ZWRITEENABLE
    { 27, 1 },      -- D3DRS_ALPHABLENDENABLE
    { 19, 5 },      -- D3DRS_SRCBLEND: source alpha
    { 20, 6 },      -- D3DRS_DESTBLEND: one less source alpha
    { 171, 1 },     -- D3DRS_BLENDOP: add
    { 15, 0 },      -- D3DRS_ALPHATESTENABLE
    { 22, 1 },      -- D3DRS_CULLMODE: none
    { 137, 0 },     -- D3DRS_LIGHTING
    { 28, 0 },      -- D3DRS_FOGENABLE
    { 29, 0 },      -- D3DRS_SPECULARENABLE
    { 52, 0 },      -- D3DRS_STENCILENABLE
    { 9, 2 },       -- D3DRS_SHADEMODE: gouraud
    { 8, 3 },       -- D3DRS_FILLMODE: solid
    { 168, 0xF },   -- D3DRS_COLORWRITEENABLE: every channel
};
-- The texture stage states, each with its stage and value
local stageStates = {
    { 0, 1, 11 },   -- COLOROP: ADDSMOOTH, the colour going toward white where the picture is grey
    { 0, 2, 2 },    -- COLORARG1: the texture
    { 0, 3, 0 },    -- COLORARG2: the vertex colour
    { 0, 4, 4 },    -- ALPHAOP: MODULATE
    { 0, 5, 2 },    -- ALPHAARG1: the texture
    { 0, 6, 0 },    -- ALPHAARG2: the vertex colour
    { 0, 11, 0 },   -- TEXCOORDINDEX
    { 0, 24, 0 },   -- TEXTURETRANSFORMFLAGS: none
    { 0, 13, 3 },   -- ADDRESSU: clamp
    { 0, 14, 3 },   -- ADDRESSV: clamp
    { 0, 16, 2 },   -- MAGFILTER: linear
    { 0, 17, 2 },   -- MINFILTER: linear
    { 0, 18, 0 },   -- MIPFILTER: none, the picture's largest level only
    { 1, 1, 1 },    -- stage 1 COLOROP: off
    { 1, 4, 1 },    -- stage 1 ALPHAOP: off
};

local device, broken, ready = nil, false, false;
local width, height = 0, 0;
local fn = nil;                   -- the device's functions, from its vtable
local texture, textureBase = nil, nil;
local scratch, viewport, view, projection, viewF, projectionF = nil, nil, nil, nil, nil, nil;
local savedTexture, savedStream, savedStride = nil, nil, nil;
local savedRender, savedStage = {}, {};
local savedVertexShader, savedPixelShader = 0, 0;
local begun, inScene = false, false;

function backend.LoadTexture(dev, path)
    local out = ffi.new('IDirect3DTexture8*[1]');
    if (ffi.C.D3DXCreateTextureFromFileA(dev, path, out) ~= ffi.C.S_OK or out[0] == nil) then
        return nil;
    end
    return d3d8.gc_safe_release(ffi.cast('IDirect3DTexture8*', out[0]));
end

function backend.Release(object)
    if (object ~= nil) then
        object.lpVtbl.Release(object);
    end
end

local NEEDED = { 'DWORD', 'UINT', 'D3DMATRIX', 'D3DVIEWPORT8', 'IDirect3DBaseTexture8*', 'IDirect3DVertexBuffer8*' };
local FUNCTIONS = { 'GetRenderState', 'SetRenderState', 'GetTextureStageState', 'SetTextureStageState', 'GetTexture',
    'SetTexture', 'GetVertexShader', 'SetVertexShader', 'GetPixelShader', 'SetPixelShader', 'GetStreamSource',
    'SetStreamSource', 'DrawPrimitiveUP', 'GetTransform', 'GetViewport', 'BeginScene', 'EndScene' };

local function Setup(dev)
    for _, name in ipairs(NEEDED) do
        if (not pcall(ffi.typeof, name)) then return false; end
    end
    local vtable = dev.lpVtbl;
    local found = {};
    for _, name in ipairs(FUNCTIONS) do
        found[name] = vtable[name];
        if (found[name] == nil) then return false; end
    end
    scratch = ffi.new('DWORD[1]');
    viewport = ffi.new('D3DVIEWPORT8[1]');
    view, projection = ffi.new('D3DMATRIX[1]'), ffi.new('D3DMATRIX[1]');
    viewF, projectionF = ffi.cast('float*', view), ffi.cast('float*', projection);
    savedTexture = ffi.new('IDirect3DBaseTexture8*[1]');
    savedStream = ffi.new('IDirect3DVertexBuffer8*[1]');
    savedStride = ffi.new('UINT[1]');
    if (found.GetViewport(dev, viewport) ~= 0) then return false; end
    width, height = tonumber(viewport[0].Width), tonumber(viewport[0].Height);
    if (width <= 0 or height <= 0) then return false; end
    local path = (addon and addon.path or '') .. 'assets\\lines\\glow.png';
    texture = backend.LoadTexture(dev, path);
    if (texture == nil) then return false; end
    textureBase = ffi.cast('IDirect3DBaseTexture8*', texture);
    fn, device = found, dev;
    return true;
end

function backend.Open()
    if (ready) then return true; end
    if (broken) then return false; end
    local dev = d3d8.get_device();
    if (dev == nil) then return false; end
    local ok, made = pcall(Setup, dev);
    if (not (ok and made)) then
        broken = true;
        return false;
    end
    ready = true;
    return true;
end

-- view x projection, row vectors, into m[0..15]
function backend.Camera(m)
    if (not ready) then return false; end
    if (fn.GetTransform(device, VIEW, view) ~= 0 or fn.GetTransform(device, PROJECTION, projection) ~= 0) then
        return false;
    end
    local a, b = viewF, projectionF;
    for r = 0, 3 do
        local a0, a1, a2, a3 = a[r * 4], a[r * 4 + 1], a[r * 4 + 2], a[r * 4 + 3];
        for c = 0, 3 do
            m[r * 4 + c] = a0 * b[c] + a1 * b[4 + c] + a2 * b[8 + c] + a3 * b[12 + c];
        end
    end
    return true;
end

function backend.Size()
    return width, height;
end

local function Save()
    local dev = device;
    inScene = fn.BeginScene(dev) == 0;   -- false where the frame's scene is still open: drawn in it
    for i, state in ipairs(renderStates) do
        scratch[0] = 0;
        fn.GetRenderState(dev, state[1], scratch);
        savedRender[i] = scratch[0];
    end
    for i, state in ipairs(stageStates) do
        scratch[0] = 0;
        fn.GetTextureStageState(dev, state[1], state[2], scratch);
        savedStage[i] = scratch[0];
    end
    savedTexture[0] = nil;
    fn.GetTexture(dev, 0, savedTexture);
    savedStream[0], savedStride[0] = nil, 0;
    fn.GetStreamSource(dev, 0, savedStream, savedStride);
    scratch[0] = 0;
    fn.GetVertexShader(dev, scratch);
    savedVertexShader = scratch[0];
    scratch[0] = 0;
    fn.GetPixelShader(dev, scratch);
    savedPixelShader = scratch[0];
end

local function Apply(occlude)
    local dev = device;
    for _, state in ipairs(renderStates) do
        local value = state[2];
        if (state[1] == ZENABLE) then value = occlude and 1 or 0; end
        fn.SetRenderState(dev, state[1], value);
    end
    for _, state in ipairs(stageStates) do
        fn.SetTextureStageState(dev, state[1], state[2], state[3]);
    end
    fn.SetTexture(dev, 0, textureBase);
    fn.SetPixelShader(dev, 0);
    fn.SetVertexShader(dev, FVF);
end

function backend.Submit(vertices, count, occlude)
    if (not ready or count < 3) then return; end
    if (not begun) then
        begun = true;
        Save();
        Apply(occlude);
    end
    fn.DrawPrimitiveUP(device, TRIANGLESTRIP, count - 2, vertices, STRIDE);
end

function backend.Close()
    if (not begun) then return; end
    begun = false;
    local dev = device;
    local stream, picture = savedStream[0], savedTexture[0];
    fn.SetVertexShader(dev, savedVertexShader);
    fn.SetPixelShader(dev, savedPixelShader);
    fn.SetStreamSource(dev, 0, stream, savedStride[0]);
    fn.SetTexture(dev, 0, picture);
    for i = #stageStates, 1, -1 do
        local state = stageStates[i];
        fn.SetTextureStageState(dev, state[1], state[2], savedStage[i]);
    end
    for i = #renderStates, 1, -1 do
        fn.SetRenderState(dev, renderStates[i][1], savedRender[i]);
    end
    -- the references the Get calls added
    backend.Release(stream);
    backend.Release(picture);
    savedStream[0], savedTexture[0] = nil, nil;
    if (inScene) then
        fn.EndScene(dev);
        inScene = false;
    end
end

-- The fog as the game last set it on the device: its colour (0xRRGGBB), start and end (the fixed pipeline's range,
-- which the game does not set everywhere: the caller judges it), or nil where they cannot be read
local FOGCOLOR, FOGSTART, FOGEND = 34, 36, 37;
local scratchF = nil;
function backend.Fog()
    if (not ready) then return nil; end
    if (scratchF == nil) then scratchF = ffi.cast('float*', scratch); end
    if (fn.GetRenderState(device, FOGCOLOR, scratch) ~= 0) then return nil; end
    local colour = tonumber(scratch[0]) % 0x1000000;
    if (fn.GetRenderState(device, FOGSTART, scratch) ~= 0) then return nil; end
    local from = tonumber(scratchF[0]);
    if (fn.GetRenderState(device, FOGEND, scratch) ~= 0) then return nil; end
    return colour, from, tonumber(scratchF[0]);
end

-- The picture's address, for the world's backend (lines_layer.lua) to hand namehook: 0 until it is loaded
function backend.TextureAddress()
    if (texture == nil) then return 0; end
    return tonumber(ffi.cast('uintptr_t', texture));
end

-- For the checks: whether it gave up, and whether it is ready
function backend.State()
    return ready, broken;
end

return backend;
