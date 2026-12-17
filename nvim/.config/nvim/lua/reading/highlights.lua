-- 只使用语言服务的符号范围。局部计时器不影响全局 updatetime。
local M = {}
local api = vim.api
local enabled, generation, shown, timer, cancel = true, 0

local function colors()
  local dark = vim.o.background == 'dark'
  api.nvim_set_hl(0, 'ReadingRead', { fg = '#081b31', bg = dark and '#69bafa' or '#89c6ff' })
  api.nvim_set_hl(0, 'ReadingWrite', { fg = '#301804', bg = dark and '#ffbd62' or '#ffb454', bold = true })
  api.nvim_set_hl(0, 'ReadingUse', { fg = '#23183a', bg = dark and '#b6a5e7' or '#c2b6ed' })
end

local function clear()
  generation = generation + 1
  if timer and not timer:is_closing() then timer:stop(); timer:close() end
  timer = nil
  if cancel then cancel(); cancel = nil end
  if shown and api.nvim_win_is_valid(shown.win) then
    for _, id in ipairs(shown.ids) do pcall(vim.fn.matchdelete, id, shown.win) end
  end
  shown = nil
end

-- GitSigns 用 line_hl_group 画整行背景，会盖过普通 extmark 的底色。
-- 只在当前窗口叠加匹配，按语义合并位置，移动时只删除自己的匹配。
function M.render(win, marks, encoding)
  local buf = api.nvim_win_get_buf(win)
  local groups = { [2] = 'ReadingRead', [3] = 'ReadingWrite' }
  local positions = {}
  for _, mark in ipairs(marks) do
    local start, stop = mark.range.start, mark.range['end']
    if start.line == stop.line then
      local line = api.nvim_buf_get_lines(buf, start.line, start.line + 1, false)[1]
      if line then
        local col = vim.str_byteindex(line, encoding, start.character, false)
        local last = vim.str_byteindex(line, encoding, stop.character, false)
        if last > col then
          local group = groups[mark.kind] or 'ReadingUse'
          positions[group] = positions[group] or {}
          table.insert(positions[group], { start.line + 1, col + 1, last - col })
        end
      end
    end
  end
  shown = { win = win, ids = {} }
  for group, ranges in pairs(positions) do
    local id = vim.fn.matchaddpos(group, ranges, 5, -1, { window = win })
    if id > 0 then table.insert(shown.ids, id) end
  end
end

local function moved()
  clear()
  if not enabled or vim.bo.buftype ~= '' or vim.bo.filetype == 'bigfile' or vim.fn.mode() ~= 'n' then return end
  local buf, win, token = api.nvim_get_current_buf(), api.nvim_get_current_win(), generation
  local tick = api.nvim_buf_get_changedtick(buf)
  local function valid()
    return generation == token and api.nvim_get_current_win() == win and api.nvim_get_current_buf() == buf
      and vim.fn.mode() == 'n' and api.nvim_buf_get_changedtick(buf) == tick
  end
  timer = vim.defer_fn(function()
    if not valid() then return end
    local col = api.nvim_win_get_cursor(win)[2]
    if vim.fn.match(api.nvim_get_current_line():sub(col + 1), [[^\k]]) < 0 then return end
    local client = vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/documentHighlight' })[1]
    if not client then return end
    local params = vim.lsp.util.make_position_params(win, client.offset_encoding)
    local ok, id = client:request('textDocument/documentHighlight', params, function(err, result)
      if not valid() then return end
      cancel = nil
      if not err and type(result) == 'table' then M.render(win, result, client.offset_encoding) end
    end, buf)
    if ok then cancel = function() client:cancel_request(id) end end
  end, 300)
end

function M.toggle()
  enabled = not enabled
  moved()
  vim.notify(enabled and '读写高亮已开启' or '读写高亮已关闭')
end

function M.setup()
  local group = api.nvim_create_augroup('ReadingHighlights', { clear = true })
  colors()
  api.nvim_create_autocmd('ColorScheme', { group = group, callback = colors })
  api.nvim_create_autocmd({ 'CursorMoved', 'WinEnter', 'BufEnter', 'InsertLeave', 'LspAttach' }, {
    group = group, callback = function(ev)
      if ev.buf == api.nvim_get_current_buf() then moved() end
    end,
  })
  api.nvim_create_autocmd({ 'BufLeave', 'WinLeave', 'InsertEnter', 'TextChanged', 'VimLeavePre' },
    { group = group, callback = clear })
end

return M
