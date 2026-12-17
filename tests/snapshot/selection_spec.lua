local snapshot = require("snapshot")
local snapshot_json = require("snapshot.json")
local build_snapshot_json = snapshot_json.build_snapshot_json
local executable = vim.fn.executable
local original = {
  jobstart = vim.fn.jobstart,
  chansend = vim.fn.chansend,
  chanclose = vim.fn.chanclose,
  jobwait = vim.fn.jobwait,
}
local saved_path = "/tmp/snapshot output.png"
local callbacks, payload
local warnings = {}

vim.fn.executable = function()
  return 1
end
vim.fn.jobstart = function(_, options)
  callbacks = options
  return 1
end
vim.fn.chansend = function(_, input)
  payload = vim.json.decode(input)
  return #input
end
vim.fn.chanclose = function()
  return 1
end
vim.fn.jobwait = function()
  callbacks.on_stdout(1, { saved_path .. "\r", "" })
  callbacks.on_stderr(1, { "Clipboard unavailable", "" })
  return { 0 }
end
local notify = vim.notify
vim.notify = function(message, level)
  if level == vim.log.levels.WARN then
    warnings[#warnings + 1] = message
  elseif level == vim.log.levels.ERROR then
    error(message)
  end
end
snapshot_json.build_snapshot_json = function(_, lines, start_row)
  local result = {}
  for i, text in ipairs(lines) do
    local spans = {}
    if start_row + i == 2 then
      spans = {
        { start = 0, ["end"] = 1, fg = "#ff0000" },
        { start = 1, ["end"] = 4, fg = "#00ff00" },
      }
    end
    result[i] = { text = text, spans = spans }
  end
  return result
end

vim.api.nvim_buf_set_lines(0, 0, -1, false, { "first", "aéX", "last" })
vim.cmd.runtime("plugin/snapshot.lua")

vim.cmd('Snapshot {"show_file_path":true}')
assert(payload.file_path == nil, "An unnamed buffer has no file path")
local working_dir = vim.fn.getcwd(-1, -1)
vim.api.nvim_buf_set_name(0, working_dir .. "/lua/../lua/source file.lua")

vim.api.nvim_win_set_cursor(0, { 2, 1 })
local keys =
  vim.api.nvim_replace_termcodes('v:Snapshot {"line_numbers":true,"show_file_path":true}<CR>', true, false, true)
vim.api.nvim_feedkeys(keys, "nx", false)
assert(
  vim.deep_equal(payload.lines, {
    { text = "é", spans = { { start = 0, ["end"] = 2, fg = "#00ff00" } } },
  }),
  vim.inspect(payload)
)
assert(payload.config.start_line == 2, vim.inspect(payload))
assert(payload.file_path == "lua/source file.lua", vim.inspect(payload))

local parent_dir = vim.fn.fnamemodify(working_dir, ":h")
vim.cmd.cd(vim.fn.fnameescape(parent_dir))
vim.cmd('Snapshot {"show_file_path":true}')
assert(payload.file_path == "lua/source file.lua", vim.inspect(payload))
vim.api.nvim_buf_set_name(0, parent_dir .. "/outside.lua")
vim.cmd('Snapshot {"show_file_path":true}')
assert(payload.file_path == "../outside.lua", vim.inspect(payload))
vim.cmd.cd(vim.fn.fnameescape(working_dir))

vim.cmd("2,2Snapshot")
assert(#payload.lines == 1 and payload.lines[1].text == "aéX", vim.inspect(payload))
assert(payload.config.start_line == 2, vim.inspect(payload))
assert(payload.file_path == nil, "File paths are hidden by default")

vim.cmd("Snapshot")
assert(#payload.lines == 3 and payload.config.start_line == 1, vim.inspect(payload))

vim.cmd('2Snapshot {"start_line":99,"font":"Input Mono"}')
assert(payload.config.start_line == 99, vim.inspect(payload))
assert(payload.config.font == "Input Mono", vim.inspect(payload))

assert(snapshot.snapshot() == saved_path, "Snapshot must preserve spaces in its output path")
assert(warnings[#warnings] == "Clipboard unavailable", "Generator warnings must remain separate from stdout")

snapshot_json.build_snapshot_json = build_snapshot_json
vim.bo.tabstop = 4
vim.api.nvim_set_hl(0, "SnapshotTabTest", { fg = 0x123456 })
vim.cmd("syntax match SnapshotTabTest /X/")
local tabbed = { "\t\tcallback()", "é\tX" }
vim.api.nvim_buf_set_lines(0, 0, -1, false, tabbed)
vim.cmd("Snapshot")
assert(payload.lines[1].text == "        callback()", vim.inspect(payload.lines[1]))
assert(payload.lines[1].indent_guides == nil, "Indent guides are hidden by default")
assert(payload.lines[2].text == "é   X", vim.inspect(payload.lines[2]))
local span = payload.lines[2].spans[1]
assert(span.start == 5 and span["end"] == 6 and span.fg == "#123456", vim.inspect(span))
assert(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), tabbed), "Snapshot must preserve tabs in the buffer")

vim.api.nvim_win_set_cursor(0, { 2, 2 })
vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("vl:Snapshot<CR>", true, false, true), "nx", false)
assert(#payload.lines == 1 and payload.lines[1].text == "   X", vim.inspect(payload.lines))
span = payload.lines[1].spans[1]
assert(span.start == 3 and span["end"] == 4, vim.inspect(span))

vim.bo.vartabstop = "2,3"
vim.bo.shiftwidth = 0
vim.cmd('1Snapshot {"indent_guides":true}')
assert(payload.lines[1].text == "     callback()", vim.inspect(payload.lines[1]))
assert(vim.deep_equal(payload.lines[1].indent_guides, { 0, 2 }), vim.inspect(payload.lines[1]))

vim.bo.vartabstop = ""
vim.bo.shiftwidth = 2
vim.api.nvim_buf_set_lines(0, 0, -1, false, { " \t  first()", "   second()", "code    rest()" })
vim.cmd('Snapshot {"indent_guides":true}')
assert(vim.deep_equal(payload.lines[1].indent_guides, { 0, 2, 4 }), vim.inspect(payload.lines[1]))
assert(vim.deep_equal(payload.lines[2].indent_guides, { 0 }), vim.inspect(payload.lines[2]))
assert(payload.lines[3].indent_guides == nil, vim.inspect(payload.lines[3]))

vim.api.nvim_win_set_cursor(0, { 1, 1 })
vim.api.nvim_feedkeys(
  vim.api.nvim_replace_termcodes('v$:Snapshot {"indent_guides":true}<CR>', true, false, true),
  "nx",
  false
)
assert(payload.lines[1].text == "     first()", vim.inspect(payload.lines[1]))
assert(vim.deep_equal(payload.lines[1].indent_guides, { 1, 3 }), vim.inspect(payload.lines[1]))

vim.api.nvim_buf_set_lines(0, 0, -1, false, {
  "",
  "  outer()",
  "    inner()",
  "",
  "        ",
  "  other()",
  "",
  "unindented()",
  "",
})
vim.cmd('Snapshot {"indent_guides":true}')
assert(
  vim.deep_equal(payload.lines[4], { text = "", spans = {}, indent_guides = { 0 } }),
  vim.inspect(payload.lines[4])
)
assert(vim.deep_equal(payload.lines[5].indent_guides, { 0 }), vim.inspect(payload.lines[5]))
assert(payload.lines[1].indent_guides == nil, vim.inspect(payload.lines[1]))
assert(payload.lines[7].indent_guides == nil, vim.inspect(payload.lines[7]))
assert(payload.lines[9].indent_guides == nil, vim.inspect(payload.lines[9]))

payload = nil
local message
vim.notify = function(output)
  message = output
end
vim.cmd("Snapshot [true]")
vim.notify = notify
assert(payload == nil and message:find("Invalid JSON arguments", 1, true), "Snapshot accepts a JSON config object")

-- Clipboard-only mode succeeds with empty stdout and returns true
local saved_config = vim.deepcopy(snapshot.config)
local notifications = {}
vim.notify = function(output, level)
  notifications[#notifications + 1] = { message = output, level = level }
end
vim.fn.jobwait = function()
  callbacks.on_stdout(1, { "" })
  callbacks.on_stderr(1, { "" })
  return { 0 }
end
local clipboard_result = snapshot.snapshot({ save_to_disk = false })
assert(clipboard_result == true, "Clipboard-only snapshot must return true on success")
assert(payload.config.save_to_disk == false and payload.config.clipboard == true, vim.inspect(payload.config))
assert(
  notifications[#notifications].message == "Snapshot copied to clipboard"
    and notifications[#notifications].level == vim.log.levels.INFO,
  vim.inspect(notifications[#notifications])
)

-- Clipboard-only mode reports generator error and returns nil
vim.fn.jobwait = function()
  callbacks.on_stdout(1, { "" })
  callbacks.on_stderr(1, { "Error: Failed to copy to clipboard", "" })
  return { 1 }
end
local failed_result = snapshot.snapshot({ save_to_disk = false })
assert(failed_result == nil, "Clipboard-only failure must return nil")
assert(
  notifications[#notifications].message:find("Failed to copy to clipboard", 1, true)
    and notifications[#notifications].level == vim.log.levels.ERROR,
  vim.inspect(notifications[#notifications])
)

-- Explicit output_path overrides save_to_disk = false in setup config
snapshot.config.save_to_disk = false
vim.fn.jobwait = function()
  callbacks.on_stdout(1, { "/tmp/out.png", "" })
  callbacks.on_stderr(1, { "" })
  return { 0 }
end
vim.cmd('Snapshot {"output_path":"/tmp/out.png"}')
assert(payload.config.save_to_disk == true, "Explicit output_path must enable save_to_disk for the call")
assert(payload.config.output_path == "/tmp/out.png", vim.inspect(payload.config))

-- Explicit save_to_disk = false overrides output_path in setup config
snapshot.config.save_to_disk = true
snapshot.config.output_path = "/tmp/default.png"
vim.fn.jobwait = function()
  callbacks.on_stdout(1, { "" })
  callbacks.on_stderr(1, { "" })
  return { 0 }
end
vim.cmd('Snapshot {"save_to_disk":false}')
assert(payload.config.save_to_disk == false, "Explicit save_to_disk=false disables saving")

-- Disabling both save_to_disk and clipboard errors before starting the generator
local started_jobs = 0
vim.fn.jobstart = function(_, options)
  started_jobs = started_jobs + 1
  callbacks = options
  return 1
end
local invalid_result = snapshot.snapshot({ save_to_disk = false, clipboard = false })
assert(invalid_result == nil, "Disabling both outputs must return nil")
assert(started_jobs == 0, "Generator must not be started when both save_to_disk and clipboard are false")
assert(
  notifications[#notifications].message:find("at least one of save_to_disk or clipboard must be enabled", 1, true)
    and notifications[#notifications].level == vim.log.levels.ERROR,
  vim.inspect(notifications[#notifications])
)

snapshot.config = saved_config
vim.notify = notify
vim.fn.executable = executable
for name, fn in pairs(original) do
  vim.fn[name] = fn
end
