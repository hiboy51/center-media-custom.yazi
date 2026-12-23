--- @since 26.9.1
-- Choose a complete layout in terminal cells before drawing anything. Text
-- widths come from Yazi, image sizes from the actual cached frame or cover.
local M = {}
local SIDE_GAP, COLUMN_GAP = 2, 3

function M.compile(value, horizontal)
	if value == false then
		return false
	end
	if value == nil or value == true then
		value = {}
	end
	assert(type(value) == "table", "responsive must be a boolean or table")
	local position = value.position == nil and "auto" or value.position
	local columns = value.columns == nil and "auto" or value.columns
	assert(position == "auto" or position == "bottom" or position == "right",
		"responsive.position must be auto, bottom or right")
	assert(columns == "auto" or columns == 1 or columns == 2, "responsive.columns must be auto, 1 or 2")
	return { position = position, columns = columns, center = horizontal ~= false }
end

-- Keep the configured reading order. Long items can occupy a whole row,
-- while shorter pairs share a common second-column start. A pair must fit
-- without truncation, including the gap and all previously accepted pairs.
local function grid(entries, limit, pair)
	local rows, left, right, width = {}, 0, 0, 0
	local i = 1
	while i <= #entries do
		local a, b = entries[i], entries[i + 1]
		if a.width > limit then
			return nil
		end
		local row = { a }
		width = math.max(width, a.width)
		if pair and b then
			local l, r = math.max(left, a.width), math.max(right, b.width)
			if l + COLUMN_GAP + r <= limit then
				left, right = l, r
				width = math.max(width, left + COLUMN_GAP + right)
				row[2] = b
				i = i + 1
			end
		end
		rows[#rows + 1] = row
		i = i + 1
	end
	if pair and #rows == #entries then
		return nil
	end
	return { rows = rows, width = width, second = pair and left + COLUMN_GAP or nil }
end

-- Prefer a larger undistorted picture. At equal size use fewer lines below
-- the picture, or a narrower single column beside it. Explicit preferences
-- only select among arrangements that can actually display every field.
function M.plan(area, entries, info, opts, cw, ch, preview)
	if not opts or #entries == 0 or area.w < 1 or area.h < 1 then
		return nil
	end
	local single = grid(entries, area.w, false)
	if not single then
		return nil -- use the regular wrapping and scrolling path
	end
	local double = opts.columns ~= 1 and grid(entries, area.w, true)
	local best
	local measured = info and info.w > 0 and info.h > 0 and cw and cw > 0 and ch and ch > 0
	local function fit(w, h)
		return math.min(1, math.floor(w * cw) / info.w, math.floor(h * ch) / info.h,
			preview.max_width / info.w, preview.max_height / info.h)
	end
	-- Do not squash a picture into the last cell of a nearly full pane.
	local minimum = measured and fit(area.w, area.h) / 2 or 0
	local function consider(g, side)
		if not g or #g.rows > area.h or (side and not measured) then
			return
		end
		local w = side and area.w - g.width - SIDE_GAP or area.w
		local h = side and area.h or area.h - #g.rows
		if info and (w < 1 or h < 1) then
			return
		end
		local scale = 0
		if measured then
			scale = fit(w, h)
			if scale <= 0 or scale < minimum then
				return
			end
			if side then
				w = math.min(w, math.ceil(info.w * scale / cw))
			end
		end
		local priority = (opts.position == (side and "right" or "bottom") and 2 or 0)
			+ (opts.columns == 2 and g.second and 1 or 0)
		if best and (priority < best.priority or (priority == best.priority and scale <= best.scale)) then
			return
		end
		local dx = side and opts.center and (area.w - w - SIDE_GAP - g.width) // 2 or 0
		best = {
			grid = g, scale = scale, priority = priority,
			image = { x = area.x + dx, y = area.y, w = w, h = h },
			right = side and area.x + dx + w + SIDE_GAP or nil,
		}
	end
	consider(double, false)
	consider(single, false)
	consider(single, true)
	consider(double, true)
	return best
end

return M
