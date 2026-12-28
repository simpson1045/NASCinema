-- Plays back what the app told mpv for each screen, and takes a picture of each.
local utils = require 'mp.utils'
local o = os.getenv('NC_REPLAY') .. '\\out\\'
local names = {'main', 'panel', 'panel-down', 'facts', 'about'}
local done = 0
local function go(i)
    local n = names[i]
    if not n then mp.command('quit') return end
    local f = io.open(o .. n .. '.json'); local log = utils.parse_json(f:read('*a')); f:close()
    local bad = 0
    for k = done + 1, #log do
        local a = log[k]
        for j, v in ipairs(a) do if type(v) == 'number' then a[j] = math.floor(v) end end
        local _, e = mp.command_native(a)
        if e then bad = bad + 1 end
    end
    done = #log
    mp.add_timeout(1.0, function()
        mp.command_native({'screenshot-to-file', o .. n .. '.png', 'window'})
        local r = io.open(o .. 'replay.txt', 'a')
        r:write(string.format('%s: %d commands so far, %d refused, window %s, sub-pos %s\n', n, done, bad, mp.get_property('osd-width'), mp.get_property('sub-pos')))
        r:close()
        go(i + 1)
    end)
end
mp.register_event('playback-restart', function() if done == 0 then done = 0; mp.add_timeout(2, function() go(1) end) end end)
