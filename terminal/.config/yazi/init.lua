require("folder-rules"):setup()
require("autosession"):setup()
require("video-preview"):setup({
	-- Large enough for a 2560x1440 preview pane. Yazi scales down to fit.
	out_w = 1920,
	out_h = 1440,
})
