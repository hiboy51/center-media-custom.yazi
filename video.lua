--- @since 26.9.1

local M = {}
local utils = require(".utils")

--- The job for the video frame to show: the scroll position, as a percentage
--- of the video, picks the frame.
local function frame(job)
	return { skip = math.min(job.skip, 90), args = job.args, file = job.file, area = job.area }
end

function M:peek(job)
	-- Scrolling moves the frame through the video as well, up to 90% of it.
	return utils.peek(self, job, ya.file_cache(frame(job)), function()
		return job.skip <= 90
	end)
end

local function missing(cache)
	local stat, err = fs.cha(cache)
	if err and err.kind ~= "NotFound" then
		return false, err
	end
	return not stat or stat.len == 0
end

-- Publish only a complete frame. A concurrent peek or preload may have
-- populated the same cache while ffmpeg was decoding.
local function save(cache, data)
	local tmp, err = fs.unique("file", Url(tostring(cache) .. ".tmp"))
	if not tmp then
		return err
	end
	local ok, err = fs.write(tmp, data)
	if ok then
		ok, err = missing(cache)
	end
	if ok then
		ok, err = fs.rename(tmp, cache)
	end
	if not ok then
		fs.remove("file", tmp)
	end
	return err
end

-- Decode just one ordinary frame. Input seeking lets ffmpeg start from
-- the preceding keyframe. The capital V excludes attached pictures.
local function decode(path, seconds, cache)
	local preview = rt.preview
	local output, err = Command("ffmpeg"):arg({
		"-v", "error", "-threads", 1, "-filter_threads", 1, "-an", "-sn", "-dn",
		"-ss", seconds, "-i", tostring(path), "-map", "0:V:0", "-vframes", 1,
		"-q:v", 31 - math.floor(preview.image_quality * 0.3),
		"-vf", string.format(
			"scale='min(%d,iw)':'min(%d,ih)':force_original_aspect_ratio=decrease:flags=fast_bilinear",
			preview.max_width, preview.max_height
		),
		"-threads", 1, "-c:v", "mjpeg", "-f", "image2pipe", "pipe:1",
	}):output()
	if not output then
		return Err("Failed to start `ffmpeg`: %s", err)
	elseif not output.status.success or output.stdout == "" then
		ya.dbg("center-media", output.status.code, output.stderr)
		return Err("`ffmpeg` could not decode a video frame at %ds", seconds)
	end
	return save(cache, output.stdout)
end

-- The 26.9.1 release raises on unknown fields. Newer builds also
-- recognize local views through is_local. Reading the field never yields.
local function is_local(spec)
	if spec.is_regular then
		return true
	end
	local ok, value = pcall(function() return spec.is_local end)
	return ok and value
end

local function thumbnail(job)
	-- Yazi 26.9.1 calls self.list_meta only on a cache miss. Keep the
	-- probe result for this call without changing the shared previewer.
	local video = require("video")
	local meta
	local proxy = setmetatable({}, { __index = video })
	function proxy.list_meta(...)
		local err
		meta, err = video.list_meta(...)
		return meta, err
	end
	local _, err = proxy:preload(job)
	if not meta or not job.file.path then
		return err
	end

	-- The keyframe-only pass can succeed without writing an image.
	local cache = ya.file_cache(job)
	local spec = job.file.url.spec
	if not cache or not is_local(spec) then
		return err
	end
	local absent, stat_err = missing(cache)
	if not absent then
		return stat_err
	end

	-- Match Yazi's integer seek time and leave its initial cover alone.
	local percent = (video.has_pic(meta) and 0 or 5) + job.skip
	if percent == 0 then
		return err
	end
	local duration = tonumber(meta.format.duration)
	if not duration or duration <= 0 then
		return err or Err("Failed to get video duration")
	end
	return decode(job.file.path, math.floor(duration * percent / 100), cache)
end

function M:preload(job)
	local err = thumbnail(frame(job))
	if err then
		ya.dbg("center-media", err)
	end
	-- A frame error belongs to this scroll position, not to the metadata
	-- shared by every frame of the file.
	local ok, meta_err = utils.cache_mediainfo(job, "")
	return ok, meta_err or err
end

return M
