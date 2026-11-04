-- Holding a frame rate (/vis target): how far past the fog small zone objects are drawn (fogcut's margin) moved
-- between a floor and a ceiling by the frames' own pace. Pure: frame times in, the margin out, so the check can
-- drive it without the game.
--
-- Frames are gathered over WINDOW seconds (one longer than LONG seconds, a zoning or a loading hitch, is left out).
-- At the end of each window: below target - SLACK fps the margin comes in by DOWN (quickly: a dip is seen); at
-- target - EVEN or better for UP_AFTER seconds running it goes out by UP (slowly: with the game's frame cap at
-- the target there is never more than the target to see, so it creeps out until it costs frames, then backs off).
-- It only ever moves between the floor (0.7: objects already 70% fog-coloured) and the ceiling (fogcut, or the
-- fog's end), so what comes and goes is far off in the fog.
local M = {}

M.WINDOW = 0.5
M.LONG = 0.25
M.SLACK = 2
M.EVEN = 0.5
M.UP_AFTER = 3
M.DOWN, M.UP = 0.03, 0.02

-- A pace starting at the ceiling.
function M.new(target, floor, ceiling)
    return { target = target, floor = floor, ceiling = ceiling, margin = ceiling, sum = 0, count = 0, steady = 0, fps = nil }
end

-- New limits (a setting changed, another zone): the margin kept within them.
function M.limits(p, target, floor, ceiling)
    p.target, p.floor, p.ceiling = target, floor, ceiling
    if p.floor > p.ceiling then p.floor = p.ceiling end
    if p.margin > p.ceiling then p.margin = p.ceiling end
    if p.margin < p.floor then p.margin = p.floor end
    return p.margin
end

-- One frame of seconds long. Answers the margin, and true when it changed with this frame.
function M.frame(p, seconds)
    if seconds == nil or seconds <= 0 then return p.margin, false end
    if seconds > M.LONG then return p.margin, false end
    p.sum, p.count = p.sum + seconds, p.count + 1
    if p.sum < M.WINDOW then return p.margin, false end
    local fps = p.count / p.sum
    local window = p.sum
    p.fps, p.sum, p.count = fps, 0, 0
    local was = p.margin
    if p.target == nil or p.target <= 0 then
        p.margin, p.steady = p.ceiling, 0
    elseif fps < p.target - M.SLACK then
        p.margin, p.steady = math.max(p.floor, p.margin - M.DOWN), 0
    elseif fps >= p.target - M.EVEN then
        p.steady = p.steady + window
        if p.steady >= M.UP_AFTER then p.margin, p.steady = math.min(p.ceiling, p.margin + M.UP), 0 end
    else
        p.steady = 0
    end
    return p.margin, p.margin ~= was
end

return M
