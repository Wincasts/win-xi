-- Sounds that overlap, through winxi.audio: its voices are opened once (Prepare), so a sound does not open
-- the sound device as it plays. Each waveOutOpen held the game's thread some 20 ms under Wine, a frame
-- shown twice (found with lens's /lens profile, 2026-11-04). Up to winxi.audio's voices at once; one
-- more cuts the oldest short.
local M = {}
local audio = require('winxi.audio')

function M.Available()
    audio.Prepare()
    return true
end

-- Nothing to look after: a voice that is done is taken again as it is
function M.Poll() end

function M.Stop()
    audio.Stop()
end

function M.Play(path)
    local ok, reason = audio.Play(path)
    -- where winxi.audio fell back to Ashita's own the sound still played: not a failure to warn of
    return true, (not ok) and reason or nil
end

return M
