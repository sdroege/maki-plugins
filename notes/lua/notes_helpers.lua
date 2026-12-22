-- Pure logic for the notes plugin: path validation, list/read/search shaping,
-- caps, and the compaction-reminder state machine. No `maki` global here so
-- the spec runs under plain luajit.

local M = {}

M.MAX_FILE_BYTES = 1024 * 1024
M.MAX_READ_BYTES = 20 * 1024
M.MAX_QUERY_CHARS = 1000
M.MAX_LIST_LIMIT = 100
M.MAX_SEARCH_FILES = 20
M.MAX_MATCHES_PER_FILE = 10
M.MAX_SCAN_FILES = 100
M.MAX_PATH_DEPTH = 8
M.HINT_LIST_CAP = 50
-- Reminder roles are positional: the first step asks to start the log, the
-- one below the last to append before compaction, the last mentions the
-- `compact` tool without asking for it. The minimum of three keeps
-- the roles distinct.
M.MIN_STEPS = 3
M.DEFAULT_REMIND_STEPS = { 0.4, 0.6, 0.8, 0.85 }

M.NO_NOTES_MSG = "no notes in this session yet: use write to create one"
M.NO_MATCHES_MSG = "no notes match the query"
M.PATH_REQUIRED_ERR = "path is required"
M.PATH_ABSOLUTE_ERR = "path must be relative"
M.PATH_INVALID_ERR = "path must not contain empty, '.', or '..' components"
M.PATH_TOO_DEEP_FMT = "path is too deep (max %d components)"
M.CONTENT_REQUIRED_ERR = "content is required"
M.QUERY_REQUIRED_ERR = "query is required"
M.TOO_BIG_FMT = "note would exceed the %d byte per-file cap: start another note file"
M.REPLACE_GATED_FMT = "note already holds %d bytes: use append to add to it or edit to change part of it, or pass force = true to replace the whole note"
M.CAP_READ_HINT = "Narrow the range with start_line/stop_line, or read a smaller note"
M.CAP_READ_FMT = "... (output truncated at %d bytes. " .. M.CAP_READ_HINT .. ")"
M.CAP_READ_TAIL_FMT = "... (showing the last %d bytes of the note. " .. M.CAP_READ_HINT .. ")"
M.CAP_READ_TAIL_TOTAL_FMT = "... (showing the last %d bytes of the note, %d lines total. " .. M.CAP_READ_HINT .. ")"
M.SCAN_CAPPED_FMT = "... (searched the first %d of %d files. Narrow with a prefix)"

local config = { remind_steps = M.DEFAULT_REMIND_STEPS, reminder_text = nil }

local function normalize_steps(list)
  if type(list) ~= "table" then
    return nil
  end
  local steps = {}
  for _, step in ipairs(list) do
    if type(step) == "number" and step == step and step > 0 and step <= 1 then
      steps[#steps + 1] = step
    end
  end
  table.sort(steps)
  -- Equal values would blur the positional roles.
  for i = #steps, 2, -1 do
    if steps[i] == steps[i - 1] then
      table.remove(steps, i)
    end
  end
  if #steps < M.MIN_STEPS then
    return nil
  end
  return steps
end

function M.setup(opts)
  opts = type(opts) == "table" and opts or {}
  local steps = normalize_steps(opts.remind_steps)
  if steps then
    config.remind_steps = steps
  end
  if type(opts.reminder_text) == "string" and opts.reminder_text ~= "" then
    config.reminder_text = opts.reminder_text
  end
  return config
end

function M.remind_steps()
  return config.remind_steps
end

-- The same reading the reminder and context_usage give, so the number always
-- looks the same however the model heard about it. The room left is part of
-- the reading: a nudge must not make the session sound closer to the end
-- than it is.
local function room_text(left)
  if left < 500 then
    return "<1k"
  end
  return ("~%dk"):format(math.floor(left / 1000 + 0.5))
end

function M.context_gauge(context_size, context_window)
  local pct = math.floor(context_size / context_window * 100 + 0.5)
  local left = math.max(0, context_window - context_size)
  return ("context %d / %d tokens (%d%% used, %s left)"):format(context_size, context_window, pct, room_text(left))
end

function M.reminder_text(context_size, context_window, step)
  if config.reminder_text then
    return config.reminder_text
  end
  local gauge = M.context_gauge(context_size, context_window)
  local steps = config.remind_steps
  if step == steps[#steps] then
    return gauge .. ": append the current state to notes. The compact tool is there for when a whole task is done, but the remaining window is still usable context"
  end
  local top = steps[#steps - 1]
  if step == nil or step == top then
    return gauge .. ": keep working. Append the current state to notes now so a compaction cannot drop it"
  end
  if step == steps[1] then
    return gauge .. ": start a note now. Notes are this session's log: append the important state so far, and keep appending as you work"
  end
  return gauge .. ": append the current state of your work to notes, so a later compaction cannot drop it"
end

-- The defer nudge rides a compaction that was just skipped, unlike the step
-- reminders: it announces a pause that ends after one turn, so the model must
-- save in this response or lose the state. The room left is part of it. The
-- save turn can only output what the window still holds, and reasoning counts
-- against that too, so the nudge names the room and asks for brief reasoning
-- and a short save.
function M.defer_text(context_size, usable)
  if config.reminder_text then
    return config.reminder_text
  end
  local left = math.max(0, usable - context_size)
  return ("automatic compaction is paused: only %s of room is left in the window, so keep your reasoning brief and this save short. Save any session state you need to keep to notes now, in this turn. Compaction runs automatically after this turn and drops unsaved state"):format(
    room_text(left)
  )
end

function M.safe_path(path)
  if type(path) ~= "string" or path == "" then
    return nil, M.PATH_REQUIRED_ERR
  end
  if path:find("\0", 1, true) then
    return nil, M.PATH_INVALID_ERR
  end
  local first = path:sub(1, 1)
  if first == "/" or first == "\\" or path:match("^%a:") then
    return nil, M.PATH_ABSOLUTE_ERR
  end
  local parts = {}
  local start = 1
  while true do
    local slash = path:find("/", start, true)
    local seg = path:sub(start, slash and slash - 1 or #path)
    if seg == "" or seg == "." or seg == ".." then
      return nil, M.PATH_INVALID_ERR
    end
    parts[#parts + 1] = seg
    if not slash then
      break
    end
    start = slash + 1
  end
  if #parts > M.MAX_PATH_DEPTH then
    return nil, (M.PATH_TOO_DEEP_FMT):format(M.MAX_PATH_DEPTH)
  end
  return table.concat(parts, "/")
end

function M.clamp(v, default, cap)
  if type(v) ~= "number" or v ~= v or v < 1 then
    return default
  end
  return math.min(math.floor(v), cap)
end

local function split_lines(s)
  if s == "" then
    return {}
  end
  local lines = {}
  local start = 1
  while true do
    local nl = s:find("\n", start, true)
    if not nl then
      lines[#lines + 1] = s:sub(start)
      break
    end
    lines[#lines + 1] = s:sub(start, nl - 1)
    start = nl + 1
  end
  return lines
end

local function clamp_line(v, total)
  if type(v) ~= "number" or v ~= v or v < 1 then
    return nil
  end
  return math.min(math.floor(v), total)
end

function M.read_slice(content, start_line, stop_line, path)
  local lines = split_lines(content)
  local total = #lines
  if total == 0 then
    return ""
  end
  local explicit = start_line ~= nil or stop_line ~= nil
  local first = clamp_line(start_line, total) or 1
  local last = clamp_line(stop_line, total) or total
  if last < first then
    last = first
  end
  local picked = {}
  for i = first, last do
    picked[#picked + 1] = lines[i]
  end
  local body = table.concat(picked, "\n")
  if not explicit then
    return M.cap_read_tail(body, total)
  end
  -- The range header already carries the total, so the cap marker stays as is.
  return M.cap_read_output(path .. " (lines " .. first .. "-" .. last .. " of " .. total .. "):\n" .. body)
end

-- Head cut, for an explicit range: the header and the start of the range the
-- model asked for stay visible.
function M.cap_read_output(s)
  if #s <= M.MAX_READ_BYTES then
    return s
  end
  -- Back off UTF-8 continuation bytes so the cut never splits a codepoint.
  local cut = M.MAX_READ_BYTES
  while cut > 0 do
    local b = s:byte(cut + 1)
    if b < 0x80 or b >= 0xC0 then
      break
    end
    cut = cut - 1
  end
  return s:sub(1, cut) .. "\n" .. (M.CAP_READ_FMT):format(M.MAX_READ_BYTES)
end

-- A note is a log of the session, so an unbounded read shows the newest
-- state: the last MAX_READ_BYTES. The cut starts at a line boundary so no
-- partial line shows; a tail holding no newline falls back to a
-- codepoint-safe byte cut. The total line count tells the model how much is
-- left to request with start_line/stop_line.
function M.cap_read_tail(s, total_lines)
  if #s <= M.MAX_READ_BYTES then
    return s
  end
  local cut = #s - M.MAX_READ_BYTES + 1
  if s:byte(cut - 1) ~= 10 then
    local nl = s:find("\n", cut, true)
    if nl and nl < #s then
      cut = nl + 1
    else
      -- No line boundary inside the tail: advance to the next codepoint
      -- start so the cut never splits a codepoint.
      while cut <= #s do
        local b = s:byte(cut)
        if b < 0x80 or b >= 0xC0 then
          break
        end
        cut = cut + 1
      end
    end
  end
  local tail = s:sub(cut)
  if total_lines then
    return (M.CAP_READ_TAIL_TOTAL_FMT):format(#tail, total_lines) .. "\n" .. tail
  end
  return (M.CAP_READ_TAIL_FMT):format(#tail) .. "\n" .. tail
end

function M.prepare_query(query)
  if type(query) ~= "string" or query == "" then
    return nil, M.QUERY_REQUIRED_ERR
  end
  return query:sub(1, M.MAX_QUERY_CHARS)
end

function M.search_lines(path, content, query, max_matches)
  local matches = {}
  local line_nr = 0
  local start = 1
  while #matches < max_matches do
    local nl = content:find("\n", start, true)
    local line = content:sub(start, nl and nl - 1 or #content)
    line_nr = line_nr + 1
    if line:find(query, 1, true) then
      matches[#matches + 1] = path .. ":" .. line_nr .. ": " .. line
    end
    if not nl then
      break
    end
    start = nl + 1
  end
  return matches
end

function M.format_search(groups)
  local lines = {}
  for _, group in ipairs(groups) do
    for _, match in ipairs(group) do
      lines[#lines + 1] = match
    end
  end
  if #lines == 0 then
    return M.NO_MATCHES_MSG
  end
  return table.concat(lines, "\n")
end

-- When the scan cap stops the search before every file was read, say so:
-- stopping silently would read as "no more matches".
function M.scan_capped_hint(scanned, total)
  if scanned >= M.MAX_SCAN_FILES and total > scanned then
    return (M.SCAN_CAPPED_FMT):format(scanned, total)
  end
  return nil
end

function M.format_list(entries)
  if #entries == 0 then
    return M.NO_NOTES_MSG
  end
  table.sort(entries, function(a, b)
    return a.path < b.path
  end)
  local lines = {}
  for i, entry in ipairs(entries) do
    local updated = os.date("%Y-%m-%d %H:%M", math.floor(entry.mtime or 0))
    lines[i] = entry.path .. "  " .. entry.bytes .. " bytes  " .. updated
  end
  return table.concat(lines, "\n")
end

function M.check_size(existing_bytes, content)
  if type(content) ~= "string" or content == "" then
    return M.CONTENT_REQUIRED_ERR
  end
  if existing_bytes + #content > M.MAX_FILE_BYTES then
    return M.TOO_BIG_FMT:format(M.MAX_FILE_BYTES)
  end
  return nil
end

-- Multi-step hysteresis. state counts how many steps have been crossed (and
-- thus nudged); a TurnComplete that crosses several new steps at once fires
-- only
-- the highest, so one event never spams several nudges. Falling below a step
-- re-arms it; the state simply tracks the steps the current fill satisfies.
-- Returns the newly crossed step to fire (nil when quiet) and the next state.
function M.should_remind(state, context_size, context_window, steps)
  state = state or 0
  if not context_size or not context_window or context_window <= 0 then
    return nil, state
  end
  local crossed = 0
  for i, step in ipairs(steps) do
    if context_size >= context_window * step then
      crossed = i
    end
  end
  if crossed > state then
    return steps[crossed], crossed
  end
  return nil, crossed
end

-- The marker file holds the highest crossed step (the hysteresis state), so a
-- restart seeds the state without re-nudging. A legacy marker ("1", planted
-- by the pre-steps single-threshold plugin at 80%) counts as the top step.
function M.state_from_marker(content, steps)
  local n = tonumber(content)
  if not n then
    return #steps
  end
  local state = 0
  for i, step in ipairs(steps) do
    if step <= n then
      state = i
    end
  end
  return state
end

function M.compact_hint(paths)
  if not paths or #paths == 0 then
    return nil
  end
  local shown = math.min(#paths, M.HINT_LIST_CAP)
  local names = {}
  for i = 1, shown do
    names[i] = paths[i]
  end
  local suffix = ""
  if shown < #paths then
    suffix = ", and " .. (#paths - shown) .. " more"
  end
  return "This session keeps notes that survive compaction unchanged: "
    .. table.concat(names, ", ")
    .. suffix
    .. ". Include in your summary the note filenames and an instruction to list them with the `notes` tool and read the relevant ones before redoing any work (the summary alone can miss filenames). Do not copy note contents into the summary."
end

-- Returned as `continue` from agent.compact.before on the pass that lets the
-- compaction through, so the first post-compaction turn starts by reading
-- notes instead of redoing work. The summary is passive text the model can
-- skim; this is a fresh message that names the files itself, so it does not
-- depend on the summary carrying them.
function M.post_compact_text(paths)
  if not paths or #paths == 0 then
    return nil
  end
  local shown = math.min(#paths, M.HINT_LIST_CAP)
  local names = {}
  for i = 1, shown do
    names[i] = paths[i]
  end
  local suffix = ""
  if shown < #paths then
    suffix = ", and " .. (#paths - shown) .. " more"
  end
  return "Compaction just replaced this session's history with a summary, which can miss details. "
    .. "Notes still saved: "
    .. table.concat(names, ", ")
    .. suffix
    .. ". Read the relevant ones with the `notes` tool before doing any work "
    .. "(command `read` with a `path`, or `list` to see them all), then continue the task."
end

return M
