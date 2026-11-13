local M = {}

local cache_path = vim.fn.stdpath("cache") .. "/openrouter-usage.json"
local endpoint = "https://openrouter.ai/api/v1/key"

M.state = {
	text = "󰚩 …",
	usage_daily = nil,
	usage_monthly = nil,
	usage_total = nil,
	limit = nil,
	last_fetch = 0,
}

local function format_status(usage_daily, limit, usage_monthly, usage_total)
	if usage_daily == nil then
		return "󰚩 …"
	end
	local parts = {}
	if limit == nil then
		table.insert(parts, string.format("$%.2f", usage_daily))
	else
		table.insert(parts, string.format("$%.2f/$%g", usage_daily, limit))
	end
	if usage_monthly ~= nil then
		table.insert(parts, string.format("$%.2f/mo", usage_monthly))
	end
	if usage_total ~= nil then
		table.insert(parts, string.format("$%.2f", usage_total))
	end
	return "󰚩 " .. table.concat(parts, " · ")
end

local function apply_data(d)
	if type(d) ~= "table" then
		return false
	end
	local usage_daily = tonumber(d.usage_daily)
	local usage_monthly = tonumber(d.usage_monthly)
	local usage_total = tonumber(d.usage_total or d.usage)
	local limit = tonumber(d.limit)
	if d.limit_remaining ~= nil and limit == nil then
		-- limit_remaining alone isn't enough, keep limit nil
	end
	if usage_daily == nil then
		return false
	end
	M.state.usage_daily = usage_daily
	M.state.usage_monthly = usage_monthly
	M.state.usage_total = usage_total
	M.state.limit = limit
	M.state.text = format_status(usage_daily, limit, usage_monthly, usage_total)
	return true
end

local function load_cache()
	local ok, lines = pcall(vim.fn.readfile, cache_path)
	if not ok or not lines then
		return
	end
	local raw = table.concat(lines, "\n")
	if raw == "" then
		return
	end
	local ok_dec, decoded = pcall(vim.json.decode, raw)
	if not ok_dec or type(decoded) ~= "table" then
		return
	end
	apply_data(decoded.data or decoded.api_key or decoded)
end

local function save_cache(usage_daily, limit, usage_monthly, usage_total)
	local payload = vim.json.encode({
		usage_daily = usage_daily,
		limit = limit,
		usage_monthly = usage_monthly,
		usage_total = usage_total,
		fetched_at = os.time(),
	})
	pcall(vim.fn.writefile, vim.split(payload, "\n"), cache_path)
end

local function handle_response(body)
	if not body or body == "" then
		return
	end
	local ok_dec, decoded = pcall(vim.json.decode, body)
	if not ok_dec or type(decoded) ~= "table" then
		return
	end
	local d = decoded.data or decoded.api_key or decoded
	if apply_data(d) then
		M.state.last_fetch = os.time()
		save_cache(M.state.usage_daily, M.state.limit, M.state.usage_monthly, M.state.usage_total)
	end
end

local function get_api_key()
	-- Prefer opencode auth file, fall back to env var. Never logs the key.
	local auth_path = vim.fn.expand("~/.local/share/opencode/auth.json")
	local ok, lines = pcall(vim.fn.readfile, auth_path)
	if ok and lines then
		local raw = table.concat(lines, "\n")
		if raw ~= "" then
			local ok_dec, decoded = pcall(vim.json.decode, raw)
			if ok_dec and type(decoded) == "table" then
				local entry = decoded.openrouter
				if type(entry) == "table" and type(entry.key) == "string" and entry.key ~= "" then
					return entry.key
				end
			end
		end
	end
	local env_key = os.getenv("OPENROUTER_API_KEY")
	if type(env_key) == "string" and env_key ~= "" then
		return env_key
	end
	return nil
end

function M.fetch()
	local key = get_api_key()
	if not key or key == "" then
		-- Keep last good value if we have one, otherwise hint
		if M.state.usage_daily == nil then
			M.state.text = "󰚩 no key"
		end
		return
	end

	if vim.system ~= nil then
		vim.system({
			"curl",
			"-sS",
			"-m",
			"10",
			endpoint,
			"-H",
			"Authorization: Bearer " .. key,
		}, { text = true }, function(obj)
			if obj.code ~= 0 then
				return
			end
			vim.schedule(function()
				handle_response(obj.stdout)
			end)
		end)
	else
		-- Fallback for older Neovim without vim.system
		vim.fn.jobstart({
			"curl",
			"-sS",
			"-m",
			"10",
			endpoint,
			"-H",
			"Authorization: Bearer " .. key,
		}, {
			stdout_buffered = true,
			on_stdout = function(_, data)
				if not data then
					return
				end
				vim.schedule(function()
					handle_response(table.concat(data, "\n"))
				end)
			end,
		})
	end
end

function M.get_status()
	return M.state.text
end

function M.setup(opts)
	opts = opts or {}
	local interval = opts.interval_seconds or { 60 * 5 }

	load_cache()
	M.fetch()

	local timer = vim.uv and vim.uv.new_timer() or vim.loop.new_timer()
	if not timer then
		return
	end
	timer:start(
		interval * 1000,
		interval * 1000,
		vim.schedule_wrap(function()
			M.fetch()
		end)
	)
end

return M
