--- @since 26.9.1
-- A layout is an ordered allowlist. Keep selectors in data, not Lua callbacks:
-- Yazi passes them from the sync setup state to isolated preview states.
local M = {}

local function field_name(key)
	return type(key) == "string" and (key:match("^%a+%.(.+)$") or key:match("^%a+ #%d+%.(.+)$"))
end

local kinds = { video = true, image = true, audio = true, application = true, text = true }

local function is_list(t)
	if type(t) ~= "table" then
		return false
	end
	local n = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k % 1 ~= 0 or k < 1 then
			return false
		end
		n = n + 1
	end
	return n == #t
end

-- Reject a misspelled configuration at setup instead of silently showing all
-- of the file's tags. A string alone is a one-field row with its original label.
function M.compile(layouts)
	if layouts == nil then
		return {}
	end
	assert(type(layouts) == "table", "layouts must be a table keyed by media type")
	local result = {}
	for kind, rows in pairs(layouts) do
		assert(kinds[kind], "unsupported layouts key: " .. tostring(kind))
		assert(is_list(rows), "layouts." .. kind .. " must be a list of rows")
		local compiled = {}
		for i, row in ipairs(rows) do
			local where = ("layouts.%s[%d]"):format(kind, i)
			if type(row) == "string" then
				row = { fields = { row } }
			end
			assert(type(row) == "table" and is_list(row.fields) and #row.fields > 0,
				where .. " needs a nonempty fields list")
			local fields = {}
			for _, field in ipairs(row.fields) do
				local keys = type(field) == "table" and field or { field }
				assert(is_list(keys) and #keys > 0, where .. " needs a field or a list of alternatives")
				for _, key in ipairs(keys) do
					assert(field_name(key), where .. ": expected Section.Field, got " .. tostring(key))
				end
				fields[#fields + 1] = keys
			end
			local label = row.label or field_name(fields[1][1])
			local sep = row.sep or " · "
			assert(type(label) == "string" and type(sep) == "string", where .. " needs string label and sep")
			compiled[i] = { fields = fields, label = label, sep = sep, pixels = row.pixels == true }
		end
		result[kind] = compiled
	end
	return result
end

-- The first stream of a kind supplies unnumbered selectors. Keep explicit
-- selectors like "Audio #2.Format" distinct, even when track 1 lacks a tag.
function M.entries(rows, output)
	local streams, entries = {}, {}
	local current
	for raw in output:gmatch("[^\r\n]+") do
		local section = raw:match("^(%a+) #%d+$") or raw:match("^%a+$")
		if section then
			current = {}
			streams[section] = streams[section] or current
			streams[raw] = streams[raw] or current
		elseif current then
			local key, value = raw:match("^(.-%S)  +: (.+)$")
			if key and not current[key] and utf8.len(value) then
				current[key] = value:gsub("%c", " ")
			end
		elseif raw:match("^Error:") then
			entries[#entries + 1] = { line = raw }
		end
	end
	for _, row in ipairs(rows) do
		local values, pixels = {}, row.pixels
		for _, alternatives in ipairs(row.fields) do
			for _, key in ipairs(alternatives) do
				local section, field = key:match("^([^.]+)%.(.+)$")
				local value = streams[section] and streams[section][field]
				if value then
					if pixels and not value:match("^%d[%d ]* pixels?$") then
						pixels = false
					end
					if row.pixels or values[#values] ~= value then
						values[#values + 1] = value
					end
					break
				end
			end
		end
		if #values > 0 then
			local label = row.label ~= "" and row.label or nil
			local prefix = label and label .. ": " or ""
			if pixels then
				for i, v in ipairs(values) do
					values[i] = v:gsub(" pixels?$", ""):gsub(" ", "")
				end
			end
			local line = prefix .. table.concat(values, row.sep) .. (pixels and " px" or "")
			entries[#entries + 1] = { label = label, line = line }
		end
	end
	return entries
end

return M
