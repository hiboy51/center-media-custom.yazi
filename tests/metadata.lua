-- Tests for the metadata side of the bundled previewer, run outside Yazi:
--
--     lua tests/metadata.lua
--
-- with Lua 5.5, the version Yazi runs plugins with.
--
-- Yazi's Lua API is stubbed with just enough to run the plugin's modules. The
-- fixtures are real `mediainfo` output for files with embedded cover art.

local here = arg[0]:match("^(.*)/[^/]*$") or "."
local root = here .. "/../"

local state = {}
ya = {
	sync = function(f)
		return function(...)
			return f(state, ...)
		end
	end,
}
rt = { preview = { tab_size = 2, wrap = 0 } }
th = { spot = {} }
ui = {
	Wrap = { NO = 0, YES = 1 },
	Align = { CENTER = "center" },
	Style = function()
		local s = {}
		function s:fg()
			return s
		end
		function s:bold()
			return s
		end
		function s:dim()
			return s
		end
		return s
	end,
	Span = function(s)
		return { s = s, style = function(self)
			return self
		end }
	end,
	Line = function(spans)
		local t = {}
		for _, span in ipairs(type(spans) == "table" and spans or { { s = spans } }) do
			t[#t + 1] = span.s
		end
		return {
			text = table.concat(t),
			width = function(self)
				return ui.width(self.text)
			end,
			align = function(self, align)
				self.alignment = align
				return self
			end,
			style = function(self)
				return self
			end,
		}
	end,
	-- Columns on screen: Thai vowel and tone marks take none, like in Yazi.
	width = function(s)
		local n = 0
		for _, c in utf8.codes(s) do
			local mark = c == 0x0E31 or (c >= 0x0E34 and c <= 0x0E3A) or (c >= 0x0E47 and c <= 0x0E4E)
			n = n + (mark and 0 or 1)
		end
		return n
	end,
	-- Wraps by columns, and drops the space a row breaks at, as Yazi's word
	-- wrapping does at a space. Returns the rows with their widths.
	lines = function(line, opt)
		local width = opt.wrap == ui.Wrap.YES and opt.width or math.huge
		local rows, used, drop = {}, 0, false
		local function row(w)
			rows[#rows + 1] = { width = function()
				return w
			end }
		end
		for _, c in utf8.codes(line) do
			local char = utf8.char(c)
			local w = ui.width(char)
			if drop and char == " " then
				drop = false
			elseif used + w > width then
				row(used)
				used, drop = w, false
			else
				used, drop = used + w, false
			end
			if used == width then
				row(used)
				used, drop = 0, true
			end
		end
		if used > 0 or #rows == 0 then
			row(used)
		end
		return rows
	end,
}

local loaded, lua_require = {}, require
require = function(name)
	if name:sub(1, 1) ~= "." then
		return lua_require(name)
	end
	local mod = name:sub(2)
	loaded[mod] = loaded[mod] or dofile(root .. mod .. ".lua")
	return loaded[mod]
end

local const = require(".const")
local utils = require(".utils")
local mediainfo = require(".mediainfo")

local function fixture(name)
	local f = assert(io.open(here .. "/fixtures/" .. name .. ".txt"))
	local s = f:read("a")
	f:close()
	return s
end

local function render(output, mime, opts)
	opts = opts or {}
	local job = { mime = mime, area = { w = opts.w or 200, h = opts.h or 200 } }
	local lines, last, eof, width = utils.metadata_lines(job, output, opts.skip or 0)
	local out = {}
	for _, l in ipairs(lines) do
		out[#out + 1] = l.text
	end
	return out, last, eof, width
end

local function setup(opts)
	state = {}
	mediainfo:setup(opts)
end

local function has(t, s)
	for _, v in ipairs(t) do
		if v == s then
			return true
		end
	end
	return false
end

local function any(t, pat)
	for _, v in ipairs(t) do
		if v:find(pat) then
			return true
		end
	end
	return false
end

local failed = 0
local function check(name, ok)
	print((ok and "ok   " or "FAIL ") .. name)
	failed = failed + (ok and 0 or 1)
end

-- Audio keeps only General and Audio, without the cover art's lines.
for _, name in ipairs({ "song.mp3", "song.flac", "song.m4a" }) do
	setup({})
	local out = render(fixture(name), "audio/x-test")
	check(name .. ": General and Audio kept", has(out, "General") and has(out, "Audio"))
	check(name .. ": Image section dropped", not has(out, "Image") and not any(out, "^Width:"))
	check(name .. ": Cover lines dropped", not any(out, "^Cover"))
	check(name .. ": default skip_labels applied", not any(out, "^Complete name:") and not any(out, "^File size:"))
	check(name .. ": no trailing blank line", out[#out] ~= "")
end

setup({ skip_labels = { "Complete name" } })
local custom = render(fixture("song.mp3"), "audio/mpeg")
check("custom skip_labels still drops the Cover lines", not any(custom, "^Cover") and any(custom, "^File size:"))

-- Other types keep every section, and their Cover lines.
setup({})
check("video keeps its sections", has(render(fixture("video.mp4"), "video/mp4"), "Video"))
check("image keeps its sections", has(render(fixture("image.png"), "image/png"), "Image"))
local as_video = render(fixture("song.mp3"), "video/x-test")
check("the filter follows the MIME type", has(as_video, "Image") and any(as_video, "^Cover: Yes"))

-- The sections option.
setup({ sections = false })
local all = render(fixture("song.mp3"), "audio/mpeg")
check("sections = false keeps everything", has(all, "Image") and any(all, "^Cover: Yes"))
setup({ sections = { audio = { "Audio" } } })
local only = render(fixture("song.mp3"), "audio/mpeg")
check("sections list keeps only those", has(only, "Audio") and not has(only, "General") and not has(only, "Image"))
setup({ skip_labels = false, sections = false })
check("skip_labels = false hides nothing", any(render(fixture("song.mp3"), "audio/mpeg"), "^Complete name:"))

local opts = { skip_labels = { "Complete name" }, sections = { audio = { "Audio" } } }
setup(opts)
check("setup leaves the caller's table alone", opts.skip_labels[1] == "Complete name" and opts.sections.audio[1] == "Audio")

-- Numbered streams match their kind, and other kinds are dropped.
setup({})
local multi = table.concat({
	"General",
	"Format                                   : Matroska",
	"",
	"Audio #1",
	"Format                                   : AAC",
	"",
	"Audio #2",
	"Format                                   : Opus",
	"",
	"Menu",
	"00:00:00.000                             : Chapter 1",
	"",
}, "\n")
local m = render(multi, "audio/x-matroska")
check("Audio #1 and Audio #2 kept", has(m, "Audio #1") and has(m, "Audio #2") and has(m, "Format: Opus"))
check("Menu dropped", not has(m, "Menu") and not any(m, "Chapter"))

-- An error written before the output stays visible.
local err = render("Error: Failed to start `mediainfo`. \n Do you have `mediainfo` installed?\n" .. fixture("song.mp3"), "audio/mpeg")
check("error line kept", err[1] == "Error: Failed to start `mediainfo`. ")

-- Scrolling and the area limit.
local full, last_full, eof_full = render(fixture("song.mp3"), "audio/mpeg")
check("whole output reaches the end", eof_full and last_full == #full)
local part, last_part, eof_part = render(fixture("song.mp3"), "audio/mpeg", { h = 5 })
check("height limits the lines", #part == 5 and last_part == 5 and not eof_part)
local skipped, last_skipped = render(fixture("song.mp3"), "audio/mpeg", { h = 5, skip = 3 })
check("skip starts further in", skipped[1] == full[4] and #skipped == 5 and last_skipped == 8)
local past, _, eof_past = render(fixture("song.mp3"), "audio/mpeg", { h = 5, skip = #full + 3 })
check("skip past the end shows nothing", #past == 0 and eof_past)
rt.preview.wrap = ui.Wrap.YES
check("narrow pane wraps long lines", #render(fixture("song.mp3"), "audio/mpeg", { w = 12 }) > #full)
rt.preview.wrap = ui.Wrap.NO

-- A line wider than the pane gets the width of the widest line that fits.
local long = "General\nFormat                                   : MPEG-4\n"
	.. "Encoding settings                        : cabac=1 / ref=1 / deblock=1:0:0 / analyse=0x3:0x113\n"
local cut = render(long, "video/mp4", { w = 40 })
check("a line wider than the pane is cut to the widest line and ends in an ellipsis",
	#cut == 3 and cut[3] == "Encoding sett…" and utf8.len(cut[3]) == utf8.len(cut[2]))
rt.preview.wrap = ui.Wrap.YES
local wrapped = render(long, "video/mp4", { w = 40 })
local joined, widest = {}, 0
for k = 3, #wrapped do
	joined[#joined + 1] = wrapped[k]
	widest = math.max(widest, utf8.len(wrapped[k]))
end
check("with wrapping on, it wraps at the widest line instead of at the pane",
	#wrapped > 3 and widest == utf8.len(wrapped[2]) and not table.concat(joined):find("…"))
check("wrapping loses no character but the spaces it breaks at",
	table.concat(joined):gsub(" ", "") == ("Encoding settings: cabac=1 / ref=1 / deblock=1:0:0 / analyse=0x3:0x113"):gsub(" ", ""))
rt.preview.wrap = ui.Wrap.NO
local narrow = render(long, "video/mp4", { w = 10 })
check("a pane too narrow for any line cuts at its edge, not at a heading's width",
	narrow[1] == "General" and narrow[2] == "Format: M…" and utf8.len(narrow[3]) == 10)
rt.preview.wrap = ui.Wrap.YES
local short = render("General\nA                                        : b\nLong                                     : "
	.. string.rep("x", 60) .. "\n", "video/mp4", { w = 40 })
check("a heading wider than every other line that fits is not wrapped", short[1] == "General" and utf8.len(short[3]) == 7)
rt.preview.wrap = ui.Wrap.NO
local _, _, _, block = render(long, "video/mp4", { w = 40 })
check("the block width counts the lines not shown", block == utf8.len("Format: MPEG-4"))
local _, _, _, lone = render("General\n", "image/svg+xml", { w = 98 })
check("metadata of a heading alone is as wide as the heading, not the pane", lone == utf8.len("General"))
local thai = render("General\nTitle                                    : สวัสดีครับ ทดสอบภาษาไทย\n", "audio/mpeg")
check("Thai vowel and tone marks do not cost the last characters", thai[2] == "Title: สวัสดีครับ ทดสอบภาษาไทย")
local exact, _, eof_exact = render(fixture("song.mp3"), "audio/mpeg", { h = #full })
check("metadata that ends exactly at the bottom of the area has reached its end", #exact == #full and eof_exact)

-- Layouts are allowlists, including when a file gains new, unrecognized tags.
local configured = {
	video = {
		{ label = "容器", fields = { "General.Format", "Video.Format", "General.File size" } },
		{ label = "尺寸", fields = { "Video.Width", "Video.Height" }, sep = " × ", pixels = true },
		{ label = "码率", fields = { { "Video.Bit rate", "General.Overall bit rate" } } },
		{ label = "缺失", fields = { "Video.Missing" } },
		{ label = "", fields = { "Video.Color space", "Video.Missing", "Video.Bit depth" }, sep = " / " },
		"Video.Frame rate",
	},
}
setup({ layouts = configured, skip_labels = { "Format" }, sections = { video = { "General" } } })
local tagged = fixture("video.mp4"):gsub("General\n", "General\nwxMeta    : private\nAIGC    : {  : hidden}\n")
local formatted, n, done = render(tagged, "video/mp4")
check("layout orders fields, including the same label from two sections",
	formatted[1] == "容器: MPEG-4 · AVC · 22.2 KiB")
check("pixels compact and join the two dimensions", formatted[2] == "尺寸: 640 × 360 px")
check("a fallback contributes only the first available value", formatted[3] == "码率: 56.0 kb/s")
check("missing fields leave no label, row or extra separator", formatted[4] == "YUV / 8 bits")
check("shorthand keeps the original label", formatted[5] == "Frame rate: 25.000 FPS")
check("unknown metadata never leaks", n == 5 and done and #formatted == 5 and not any(formatted, "private"))
check("compilation does not mutate the caller", configured.video[6] == "Video.Frame rate")
check("other media retain the ordinary filters", has(render(fixture("image.png"), "image/png"), "Image"))
local pages = render(tagged, "video/mp4", { skip = 1, h = 2 })
check("scrolling uses formatted rows", #pages == 2 and pages[1] == formatted[2] and pages[2] == formatted[3])
local fallback = render(tagged:gsub("Bit rate  +: 56.0 kb/s", ""), "video/mp4")
check("missing primary selector falls back", fallback[3] == "码率: 60.7 kb/s")
local problem = render("Error: tool failure\n" .. tagged, "video/mp4")
check("a layout keeps tool errors", problem[1] == "Error: tool failure")
setup({ layouts = { audio = { "Audio.Format", "Audio #2.Format" }, video = {} } })
local numbered = render(multi, "audio/mpeg")
check("select the first or a numbered stream", numbered[1] == "Format: AAC" and numbered[2] == "Format: Opus")
check("an empty allowlist hides every tag", #render(tagged, "video/mp4") == 0)
check("a missing match cannot fall back to all tags", #render("General\nTitle   : private", "audio/mpeg") == 0)
setup({ layouts = { image = {
	{ label = "Format", fields = { "General.Format", "Image.Format" } },
	{ label = "Size", fields = { "Image.Width", "Image.Height" }, pixels = true, sep = " × " },
} } })
local square = render(fixture("image.png"), "image/png")
check("a repeated format prints once", square[1] == "Format: PNG")
check("a square image retains its height", square[2] == "Size: 600 × 600 px")
setup({ layouts = { audio = { "General.Title", "Audio.Format" } } })
rt.preview.wrap = ui.Wrap.YES
local narrow_custom = render("General\nTitle    : " .. string.rep("x", 40) .. "\nAudio\nFormat    : AAC", "audio/mpeg", { w = 24 })
check("long custom rows use the full pane width", #narrow_custom == 3)
rt.preview.wrap = ui.Wrap.NO
check("reject a misspelled type", not pcall(setup, { layouts = { viedo = { "Video.Format" } } }))
check("reject a row used as the layout", not pcall(setup, { layouts = { video = { fields = { "Video.Width" } } } }))
check("reject a sparse list", not pcall(setup, { layouts = { image = { [2] = "Image.Width" } } }))
check("reject a selector without a section", not pcall(setup, { layouts = { video = { "Width" } } }))
setup({})
check("unsetting layouts restores original sections", has(render(tagged, "video/mp4"), "General"))

-- The session caches.
state = {}
for i = 1, 25 do
	utils.set_states("ns", "key" .. i, i)
end
local kept = 0
for _ in pairs(state.ns) do
	kept = kept + 1
end
check("set_states keeps the last 10 keys", kept == 10 and state.ns.key25 == 25 and state.ns.key15 == nil)
utils.set_states("ns", "key20", "again")
check("set_states updates a key in place", state.ns.key20 == "again" and #state["ns:order"] == 10)

local tmp = os.tmpname()
local f = assert(io.open(tmp, "w"))
f:write("Error: Failed to start `mediainfo`.\n")
f:close()
state = {}
utils.read_mediainfo_cached_file(tmp)
f = assert(io.open(tmp, "w"))
f:write("General\n")
f:close()
check("an error is read again from disk", utils.read_mediainfo_cached_file(tmp) == "General\n")
os.remove(tmp)

state = {}
check("step is 0 before any seek", utils.step({ skip = 0 }) == 0)
state[const.STATE_KEY.units] = 5
check("step counts seek units", utils.step({ skip = 15 }) == 3)

-- utils.peek, for a module without an image, with the metadata cached on disk.
local cache = os.tmpname()
f = assert(io.open(cache .. const.suffix, "w"))
f:write(fixture("song.mp3"))
f:close()
local drawn, emitted
ya.file_cache = function()
	return cache
end
ya.preview_widget = function(_, widgets)
	drawn = widgets
end
ya.emit = function(cmd, args)
	emitted = { cmd = cmd, args = args }
end
ui.render = function() end
ui.Clear = function()
	return { clear = true }
end
ui.Rect = function(r)
	return r
end
ui.Text = function(lines)
	local t = { lines = lines }
	function t:area(rect)
		t.rect = rect
		return t
	end
	function t:wrap()
		return t
	end
	return t
end
local module = { preload = function()
	return true
end }
-- Returns the metadata rows peek drew and the area it drew them in.
local function peek(skip, more, image, rows)
	state, drawn, emitted = { [const.STATE_KEY.units] = 5 }, nil, nil
	local area = { x = 0, y = 0, w = 80, h = rows or 10 }
	utils.peek(module, { skip = skip, mime = "audio/mpeg", args = {}, file = { url = "song.mp3" }, area = area }, image, more)
	local text = drawn and drawn[#drawn]
	return text and text.lines or {}, text and text.rect
end
local function last(lines)
	return lines[#lines] and lines[#lines].text
end
check("peek shows the metadata", peek(0)[1] and peek(0)[1].text == "General")
check("peek past the end with nothing more scrolls back", #peek(200) == 0 and emitted and emitted.args[1] == 195)
local back = peek(200, function()
	return true
end)
check("peek past the end with more to show keeps the last metadata", #back > 0 and not emitted)
local shown
ya.image_info = function(url)
	return url == "blank.png" and { w = 1, h = 1 } or nil
end
ya.image_show = function()
	shown = true
end
local lines = peek(0, nil, "blank.png")
check("peek draws no image for the blank cover, only the metadata", lines[1] and lines[1].text == "General" and not shown)
lines = peek(0)
check("metadata that does not fit ends in an ellipsis", #lines == 10 and last(lines) == "…")
check("the ellipsis is centered", lines[#lines].alignment == ui.Align.CENTER)
lines = peek(0, nil, nil, 100)
check("metadata that fits has no ellipsis", #lines > 10 and last(lines) ~= "…")
fs = { cha = function()
	return {}
end }
-- An image 3 rows tall, moved 2 rows down by the centering.
local image_height
ya.image_show = function(_, area)
	image_height = area.h
	return { h = 5 }, nil, 2
end
local rect
lines, rect = peek(0, nil, "cover.jpg")
check("the image gets half of a 10-row pane when the metadata is long", image_height == 5)
check("metadata under an image leaves as much room below it as the image above", rect.h == 3 and #lines == 3 and last(lines) == "…")
local block_width = select(4, utils.metadata_lines({ mime = "audio/mpeg", area = { w = 80, h = 10 } }, fixture("song.mp3"), 0))
check("the block width goes along with the lines", block_width and drawn[#drawn].lines.width == block_width)
peek(0, nil, "cover.jpg", 11)
check("the image gets the extra row in an odd-height pane", image_height == 6)
peek(0, nil, "cover.jpg", 1)
check("one visible row is enough for an image", image_height == 1)
-- Layout decisions use measured terminal columns, not byte counts.
local responsive = require(".responsive")
local portrait = { w = 834, h = 1112 }
local landscape = { w = 1920, h = 1080 }
local limits = { max_width = 3840, max_height = 2160 }
local fields = { { width = 26 }, { width = 18 }, { width = 14 }, { width = 27 }, { width = 16 }, { width = 17 } }
local function plan(w, h, info, options, entries)
	return responsive.plan({ x = 7, y = 1, w = w, h = h }, entries or fields, info,
		responsive.compile(options, false), 11, 25, limits)
end
local wide = plan(85, 31, portrait)
check("a portrait uses the entire height beside six rows",
	wide.right == 62 and wide.image.w == 53 and wide.image.h == 31 and #wide.grid.rows == 6)
local compact = plan(68, 31, portrait)
check("a medium pane keeps three complete pairs below the image",
	not compact.right and compact.image.h == 28 and compact.grid.second == 29 and #compact.grid.rows == 3)
local narrow_grid = plan(48, 31, portrait)
check("a wide value can claim a row while narrower pairs stay aligned",
	not narrow_grid.right and #narrow_grid.grid.rows == 4 and #narrow_grid.grid.rows[2] == 1)
local slim = plan(31, 31, portrait)
check("one column below when there is no usable pair", not slim.right and not slim.grid.second and #slim.grid.rows == 6)
check("landscape uses two columns below", not plan(85, 31, landscape).right and plan(85, 31, landscape).grid.second)
check("forced bottom and one column", plan(85, 31, portrait, {position = "bottom", columns = 1}).image.h == 25)
check("two columns on the right when requested and room permits",
	plan(125, 31, portrait, {position = "right", columns = 2}).grid.second
	and plan(125, 31, portrait, {position = "right", columns = 2}).right)
check("missing dimensions never guess a right-hand position",
	not responsive.plan({x=0,y=0,w=85,h=31}, fields, portrait, responsive.compile(true)).right)
check("a long field falls back to normal wrapping", not plan(20, 31, portrait))
check("a nearly full pane still leaves room for a useful image", not plan(32, 7, portrait))
check("responsive can be disabled", not plan(85, 31, portrait, false))
check("reject an invalid position", not pcall(setup, { responsive = { position = "above" } }))
check("reject an invalid column count", not pcall(setup, { responsive = { columns = 0 } }))
local bounded, ordered = true, true
for _, info in ipairs({ portrait, landscape, { w = 75, h = 120 } }) do
	for w = 1, 132, 3 do
		for h = 1, 43, 2 do
			local p = plan(w, h, info)
			if p then
				local pic = p.image
				local grid = p.grid
				bounded = bounded and pic.w >= 1 and pic.h >= 1 and pic.w % 1 == 0 and pic.h % 1 == 0
					and pic.x + pic.w <= 7 + w and pic.h <= h and grid.width <= w and #grid.rows <= h
					and ((p.right and pic.x + pic.w < p.right and p.right + grid.width <= 7 + w)
					or (not p.right and pic.h + #grid.rows <= h))
				local n = 0
				for _, row in ipairs(grid.rows) do
					if row[2] then
						bounded = bounded and row[1].width < grid.second and grid.second + row[2].width <= grid.width
					end
					for _, e in ipairs(row) do
						n = n + 1
						ordered = ordered and e == fields[n]
					end
				end
				ordered = ordered and n == #fields
			end
		end
	end
end
check("resize sweep keeps positive whole cells, bounded blocks and disjoint columns", bounded)
check("resize sweep preserves every field exactly once in reading order", ordered)

-- Render an actual configured layout through the same peek used for video.
setup({ horizontal = false, layouts = { video = {
	{ label = "A", fields = { "General.Format" } },
	{ label = "B", fields = { "Video.Width" } },
	{ label = "C", fields = { "Video.Height" } },
	{ label = "D", fields = { "Video.Format" } },
} } })
rt.term = { cell_size = function() return 11, 25 end }
rt.preview.max_width, rt.preview.max_height = limits.max_width, limits.max_height
ya.image_info = function() return portrait end
local image_rect
ya.image_show = function(_, r)
	image_rect = r
	return { h = r.h }, nil, 0
end
local sample = "General\nFormat    : MP4\nVideo\nWidth    : 834\nHeight    : 1112\nFormat    : AVC\n"
state[const.STATE_KEY.cached_mediainfo] = { [cache .. const.suffix] = sample }
local function at(w, skip)
	drawn, emitted = nil, nil
	utils.peek(module, { skip = skip, mime = "video/mp4", args = {}, file = { url = "frame" },
		area = { x = 4, y = 1, w = w, h = 31 } }, "frame", function() return skip <= 90 end)
	return drawn and drawn[#drawn]
end
local side = at(85, 0)
check("right metadata is separate and vertically aligned with the frame",
	side.rect.x == image_rect.x + image_rect.w + 2 and side.rect.y == 14 and #side.lines == 4)
local sought = at(85, 5)
check("seeking keeps the entire visible grid", #sought.lines == 4 and sought.lines[1].text == "A: MP4"
	and sought.lines[4].text == "D: AVC" and not emitted)
utils.peek(module, { skip = 5, mime = "video/mp4", args = { no_preview = true }, file = { url = "frame" },
	area = { x = 4, y = 1, w = 85, h = 31 } })
check("hiding the frame keeps the video position and all fields",
	not emitted and drawn[#drawn].lines[2].text == "C: 1112   D: AVC")
local pair = at(40, 5)
check("a resize during seek renders two styled pairs", #pair.lines == 2 and pair.lines[1].text == "A: MP4    B: 834"
	and pair.lines[2].text == "C: 1112   D: AVC" and pair.rect.y == 30)
state[const.STATE_KEY.units] = 5
at(85, 95)
check("the last valid frame remains the seek limit", emitted and emitted.args[1] == 90 and emitted.args.upper_bound)

setup({})
module.preload = function()
	return true, "Failed to start `ffmpeg`."
end
lines = peek(0)
check("an error shows first even when the metadata fills the pane", lines[1] and lines[1].text == "Failed to start `ffmpeg`.")
module.preload = function()
	return false, "Permission denied"
end
lines = peek(0)
check("a cache that cannot be written shows why", #lines == 1 and lines[1].text == "Permission denied")
os.remove(cache .. const.suffix)
os.remove(cache)

print(failed == 0 and "all passed" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
