require("folder-rules"):setup()
require("autosession"):setup()
require("video-preview"):setup({
	-- Large enough for a 2560x1440 preview pane. Yazi scales down to fit.
	out_w = 1920,
	out_h = 1440,
})

-- Right-click context menu (yazi-ssh)
-- https://github.com/afromero/yazi-ssh
local original_entity_click = Entity.click
function Entity:click(event, up)
	if up or event.is_middle then
		return
	end
	ya.emit("reveal", { self._file.url })
	if event.is_right then
		ya.emit("plugin", { "yazi-ssh" })
	else
		original_entity_click(self, event, up)
	end
end
