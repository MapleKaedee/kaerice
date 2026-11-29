-- Copied from DMS into kaerice; edit freely.

hl.monitor({ output = "eDP-1", mode = "1920x1080@144.003", position = "0x0", scale = 1, vrr = 0 })
hl.monitor({ output = "eDP-2", mode = "1920x1080@144.003", position = "0x0", scale = 1, vrr = 0, bitdepth = 10, cm = "adobe", sdr_eotf = "srgb" })
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- Settings > Display writes monitors.lua at Keep; extra adds what the page does not set, by port name.
local extra = { ["eDP-2"] = { bitdepth = 10, cm = "adobe", sdr_eotf = "srgb" } }
local ok, saved = pcall(dofile, (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/kaerice/monitors.lua")
for _, rule in ipairs(ok and saved or {}) do
    for k, v in pairs(extra[rule.port] or {}) do rule[k] = v end
    rule.port = nil
    hl.monitor(rule)
end
