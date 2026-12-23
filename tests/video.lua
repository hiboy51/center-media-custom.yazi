-- Run outside Yazi with lua tests/video.lua.
local here = arg[0]:match("^(.*)/[^/]*$") or "."
local failed = 0
local function check(name, ok)
	print((ok and "ok   " or "FAIL ") .. name)
	failed = failed + (ok and 0 or 1)
end

local path = "/tmp/video with spaces.mp4"
local opts, files, calls
local function cache(job)
	if not opts.no_cache then
		return "frame-" .. job.skip
	end
end

rt = { preview = { max_width = 640, max_height = 480, image_quality = 80 } }
ya = { file_cache = cache, dbg = function() end }
Url = function(s) return s end
Err = string.format
fs = {
	cha = function(file)
		if opts.unreadable then
			return nil, { kind = "PermissionDenied" }
		elseif files[file] then
			return { len = #files[file] }
		end
		return nil, { kind = "NotFound" }
	end,
	unique = function(_, file)
		assert(not files[file])
		if opts.tmp_error then
			return nil, "cannot create temporary file"
		end
		files[file] = ""
		return file
	end,
	write = function(file, data)
		assert(file:match("%.tmp$"))
		files[file] = data
		if opts.write_error then
			return false, "write failed"
		end
		if opts.concurrent then
			files[calls.target] = "concurrent"
		end
		return true
	end,
	rename = function(from, to)
		assert(to == calls.target)
		if opts.rename_error then
			return false, "rename failed"
		end
		files[to], files[from] = files[from], nil
		return true
	end,
	remove = function(_, file)
		files[file] = nil
	end,
}
Command = function(name)
	assert(name == "ffmpeg" and not calls.args)
	return {
		arg = function(self, args)
			calls.args = args
			return self
		end,
		output = function()
			if opts.spawn_error then
				return nil, "missing binary"
			end
			return { status = { success = not opts.exit_error }, stdout = opts.stdout or "jpeg", stderr = "decoder" }
		end,
	}
end

-- Yazi probes only after missing the cache. Its keyframe pass can
-- return success without producing a file, or return an error.
local function probe(input)
	assert(input == path)
	calls.probes = calls.probes + 1
	if opts.probe_error then
		return nil, "probe failed"
	end
	return { format = { duration = opts.duration or "8.057007" }, pic = opts.pic }
end
package.loaded.video = {
	list_meta = probe,
	has_pic = function(meta) return meta.pic end,
	preload = function(self, job)
		local key = cache(job)
		calls.target = key
		if not key or (files[key] and #files[key] > 0) then
			return true
		end
		local meta, err = self.list_meta(job.file.path)
		if not meta then
			return true, err
		end
		files[key] = opts.builtin
		return true, opts.builtin_error
	end,
}
package.loaded[".utils"] = {
	cache_mediainfo = function(job, message)
		assert(message == "")
		calls.metadata_skip = job.skip
		return true, opts.metadata_error
	end,
}
local video = dofile(here .. "/../video.lua")
local function run(skip, options)
	opts, calls, files = options or {}, { probes = 0 }, {}
	files["frame-" .. skip] = opts.existing
	local file = { path = path, url = { spec = opts.spec or { is_local = true } } }
	local ok, err = video:preload({ skip = skip, file = file, args = {} })
	assert(ok and calls.metadata_skip == skip and calls.probes <= 1)
	assert(package.loaded.video.list_meta == probe)
	for key in pairs(files) do
		assert(not key:match("%.tmp$"), "leaked temporary file")
	end
	return files[calls.target], err
end

local function option(name)
	for i, arg in ipairs(calls.args or {}) do
		if arg == name then
			return calls.args[i + 1]
		end
	end
end

check("cache hit skips probing and decoding",
	run(8, { existing = "cached" }) == "cached" and calls.probes == 0 and not calls.args)
check("the built-in preview wins", run(8, { builtin = "keyframe" }) == "keyframe" and not calls.args)
check("an absent image at 13% is decoded at 1s", run(8) == "jpeg" and option("-ss") == 1 and calls.probes == 1)
check("one ordinary frame is decoded", option("-i") == path and option("-vframes") == 1 and not option("-skip_frame"))
check("the preview size and quality are kept",
	option("-vf"):find("640") and option("-vf"):find("480") and option("-q:v") == 7)
check("a zero-byte output is retried", run(0, { builtin = "" }) == "jpeg" and option("-ss") == 0)
local image, err = run(120, { builtin_error = "No more keyframes available" })
check("a recovered error is cleared and the image stops at 95%",
	image == "jpeg" and not err and calls.target == "frame-90" and option("-ss") == 7)
check("the initial cover is left to Yazi", not run(0, { pic = true }) and not calls.args)
check("scrolling past a cover starts at 0%",
	run(8, { pic = true }) == "jpeg" and option("-ss") == 0 and option("-map") == "0:V:0")
check("a remote file has no local fallback", not run(8, { spec = { is_local = false } }) and not calls.args)
local strict = { __index = function(_, key) error("unknown field " .. key) end }
check("stable Yazi supports regular files", run(8, { spec = setmetatable({ is_regular = true }, strict) }) == "jpeg")
check("stable Yazi skips unknown remote types", not run(8, { spec = setmetatable({ is_regular = false }, strict) }) and not calls.args)
check("no cache means no fallback", not run(8, { no_cache = true }) and not calls.args)
image, err = run(8, { duration = "0" })
check("a zero duration is reported without a seek", not image and err and not calls.args)
check("a concurrent cache entry wins", run(8, { concurrent = true }) == "concurrent")
image, err = run(8, { metadata_error = "metadata failed", exit_error = true })
check("a metadata error still reaches the preview", not image and err == "metadata failed")
for _, case in ipairs({
	{ "probe error", { probe_error = true } },
	{ "unreadable cache", { unreadable = true } },
	{ "start failure", { spawn_error = true } },
	{ "empty output", { stdout = "" } },
	{ "failed decode with partial data", { exit_error = true } },
	{ "temporary file failure", { tmp_error = true } },
	{ "write failure", { write_error = true } },
	{ "rename failure", { rename_error = true } },
}) do
	image, err = run(8, case[2])
	check(case[1] .. " is reported without caching a frame", not image and err)
end

print(failed == 0 and "all passed" or (failed .. " failed"))
os.exit(failed == 0 and 0 or 1)
