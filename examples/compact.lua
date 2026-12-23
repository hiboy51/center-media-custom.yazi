-- 可直接放进 Yazi 的 init.lua。每个媒体类型的行顺序即显示顺序。
-- 字符串保留原字段名。fields 中的子列表按顺序取第一个有值的字段。
require("center-media-custom"):setup({
	horizontal = false,
	vertical = false,
	text = "off",
	-- 自适应为默认值。position 可选 "right" 或 "bottom"，columns 可选 1 或 2。
	responsive = { position = "auto", columns = "auto" },
	layouts = {
		video = {
			{ label = "格式", fields = { "General.Format", "Video.Format", "General.File size" } },
			{ label = "尺寸", fields = { "Video.Width", "Video.Height" }, sep = " × ", pixels = true },
			{ label = "时长", fields = { { "General.Duration", "Video.Duration" } } },
			{ label = "帧率", fields = { { "Video.Frame rate", "General.Frame rate" }, "Video.Frame rate mode" } },
			{ label = "码率", fields = { { "Video.Bit rate", "General.Overall bit rate" } } },
			{ label = "色彩", fields = { "Video.Color space", "Video.Bit depth" } },
		},
		image = {
			{ label = "格式", fields = { "General.Format", "Image.Format", "General.File size" } },
			{ label = "尺寸", fields = { "Image.Width", "Image.Height" }, sep = " × ", pixels = true },
			{ label = "色彩", fields = { "Image.Color space", "Image.Bit depth" } },
			{ label = "压缩", fields = { "Image.Compression mode" } },
		},
		audio = {
			{ label = "曲名", fields = { { "General.Title", "General.Track name" } } },
			{ label = "艺人", fields = { { "General.Performer", "General.Album/Performer" } } },
			{ label = "专辑", fields = { "General.Album" } },
			{ label = "格式", fields = { "General.Format", "Audio.Format", "General.File size" } },
			{ label = "时长", fields = { { "General.Duration", "Audio.Duration" } } },
			{ label = "音频", fields = { "Audio.Sampling rate", "Audio.Bit depth", "Audio.Channel(s)" } },
			{ label = "码率", fields = { { "Audio.Bit rate", "General.Overall bit rate" }, "Audio.Compression mode" } },
		},
	},
})
