-- Loaded only when Yazi opens mpv.
-- Videos start muted and playing. A finished video loops in place.

local function start_video()
	mp.add_timeout(0, function()
		local video = mp.get_property_native("current-tracks/video")
		local image = video and mp.get_property_native("current-tracks/video/image")
		if not video or image then
			return
		end
		mp.set_property_bool("mute", true)
		mp.set_property_bool("pause", false)
	end)
end

mp.register_event("file-loaded", start_video)

-- Up and down move through the folder. Left and right still seek.
mp.add_forced_key_binding("UP", "yazi-prev", function()
	mp.command("playlist-prev")
end, { repeatable = true })
mp.add_forced_key_binding("DOWN", "yazi-next", function()
	mp.command("playlist-next")
end, { repeatable = true })
