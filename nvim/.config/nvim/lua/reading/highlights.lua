-- 只使用语言服务的符号范围。局部计时器不影响全局 updatetime。
local M = {}
local api = vim.api
local enabled, generation, shown, timer, cancel = true, 0
local cached, jump_id = nil, 0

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

-- get_node 不会主动解析。高亮未启动或刚编辑时，先让语法树与本次 LSP 坐标一致。
local function access_node(buf, row, col)
  local parser = vim.treesitter.get_parser(buf)
  if not parser then return end
  if not parser:is_valid(true) then
    -- 大文件不强制同步解析。暂用 LSP 结果，语法树就绪后重新分类。
    if api.nvim_buf_get_offset(buf, api.nvim_buf_line_count(buf)) > 512 * 1024 then return nil, parser end
    parser:parse()
  end
  return parser:named_node_for_range({ row, col, row, col })
end

-- ts_ls 有时把赋值也报为读，clangd 常把初始化报成普通文本。
-- 只补全确切的赋值目标，不把 obj.field = ... 的 obj 算作写入。
function M.access(buf, mark, encoding)
  if not buf or not api.nvim_buf_is_loaded(buf) or mark.kind == 3 then return mark.kind end
  local ft = vim.bo[buf].filetype
  if not (ft:match('^typescript') or ft:match('^javascript') or ft == 'c' or ft == 'cpp') then return mark.kind end
  local start = mark.range.start
  local line = api.nvim_buf_get_lines(buf, start.line, start.line + 1, false)[1]
  if not line then return mark.kind end
  local col = vim.str_byteindex(line, encoding, start.character, false)
  local ok, node, pending = pcall(access_node, buf, start.line, col)
  if not ok or not node then return mark.kind, pending end
  local parent = node:parent()
  if parent and (parent:type() == 'member_expression' or parent:type() == 'field_expression')
    and (parent:field('property')[1] == node or parent:field('field')[1] == node) then
    node, parent = parent, parent:parent()
  end
  if not parent then return mark.kind end
  local kind = parent:type()
  if (kind == 'variable_declarator' and parent:field('name')[1] == node and parent:field('value')[1])
    or (kind == 'init_declarator' and parent:field('declarator')[1] == node)
    or ((kind == 'assignment_expression' or kind == 'augmented_assignment_expression') and parent:field('left')[1] == node)
    or kind == 'update_expression' then return 3 end
  return mark.kind
end

-- 统一转成 Neovim 行号和字节列，移动和着色共用同一份语义范围。
local function ranges(buf, marks, encoding)
  local rows, pending = {}, nil
  for _, mark in ipairs(marks) do
    local start, stop = mark.range.start, mark.range['end']
    if start.line == stop.line then
      local line = api.nvim_buf_get_lines(buf, start.line, start.line + 1, false)[1]
      if line then
        local col = vim.str_byteindex(line, encoding, start.character, false)
        local last = vim.str_byteindex(line, encoding, stop.character, false)
        if last > col then
          local kind, deferred = M.access(buf, mark, encoding)
          pending = pending or deferred
          rows[#rows + 1] = { row = start.line + 1, col = col, stop = last, kind = kind }
        end
      end
    end
  end
  table.sort(rows, function(a, b) return a.row < b.row or (a.row == b.row and a.col < b.col) end)
  cached = { buf = buf, tick = api.nvim_buf_get_changedtick(buf), rows = rows, pending = pending }
  return rows
end

local function lookup(buf, pos)
  if cached and cached.buf == buf and cached.tick == api.nvim_buf_get_changedtick(buf) then
    if cached.pending and cached.pending:is_valid(true) then cached = nil; return end
    for _, m in ipairs(cached.rows) do
      if m.row == pos[1] and pos[2] >= m.col and pos[2] < m.stop then return cached.rows end
    end
  end
end

-- GitSigns 的整行背景会盖过普通 extmark。只在当前窗口叠加匹配。
local function paint(win, rows)
  local groups = { [2] = 'ReadingRead', [3] = 'ReadingWrite' }
  local positions = {}
  for _, m in ipairs(rows) do
    local group = groups[m.kind] or 'ReadingUse'
    positions[group] = positions[group] or {}
    table.insert(positions[group], { m.row, m.col + 1, m.stop - m.col })
  end
  shown = { win = win, ids = {} }
  for group, ranges in pairs(positions) do
    local id = vim.fn.matchaddpos(group, ranges, 5, -1, { window = win })
    if id > 0 then table.insert(shown.ids, id) end
  end
end

function M.render(win, marks, encoding)
  paint(win, ranges(api.nvim_win_get_buf(win), marks, encoding))
end

function M.jump(step, writes, times)
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local pos, count = api.nvim_win_get_cursor(win), times or vim.v.count1
  local tick = api.nvim_buf_get_changedtick(buf)
  jump_id = jump_id + 1
  local token = jump_id
  local function go(rows)
    local targets, before = {}, 0
    for _, m in ipairs(rows) do
      if not writes or m.kind == 3 then
        targets[#targets + 1] = m
        if m.row < pos[1] or (m.row == pos[1] and m.stop <= pos[2]) then before = before + 1
        elseif step > 0 and m.row == pos[1] and m.col <= pos[2] then before = before + 1 end
      end
    end
    if #targets == 0 then return vim.notify(writes and '語言服務未標出寫入位置' or '當前文件沒有引用') end
    local at = step > 0 and before + count or before + 1 - count
    local dest = targets[(at - 1) % #targets + 1]
    if dest.row == pos[1] and dest.col <= pos[2] and pos[2] < dest.stop then
      if #targets == 1 then vim.notify(writes and '這裏是唯一寫入點' or '這裏是唯一引用') end
      return
    end
    vim.cmd("normal! m'")
    api.nvim_win_set_cursor(win, { dest.row, dest.col })
    vim.cmd('normal! zv')
  end
  local saved = lookup(buf, pos)
  if saved then return go(saved) end
  local client = vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/documentHighlight' })[1]
  if not client then return vim.notify('當前文件沒有可用的語義高亮，試試空格 rf') end
  local params = vim.lsp.util.make_position_params(win, client.offset_encoding)
  client:request('textDocument/documentHighlight', params, function(err, marks)
    if token ~= jump_id or api.nvim_get_current_win() ~= win or api.nvim_get_current_buf() ~= buf
      or vim.fn.mode() ~= 'n' or api.nvim_buf_get_changedtick(buf) ~= tick
      or not vim.deep_equal(pos, api.nvim_win_get_cursor(win)) then return end
    if err then return vim.notify('無法獲取當前符號的引用') end
    go(ranges(buf, marks or {}, client.offset_encoding))
  end, buf)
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
    local pos = api.nvim_win_get_cursor(win)
    local saved = lookup(buf, pos)
    if saved then return paint(win, saved) end
    local col = pos[2]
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
  vim.notify(enabled and '讀寫高亮已開啓' or '讀寫高亮已關閉')
end

function M.setup(navigate)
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
  api.nvim_create_autocmd({ 'BufUnload', 'LspDetach' }, { group = group, callback = function(ev)
    if cached and cached.buf == ev.buf then cached = nil end
  end })
  for _, direction in ipairs({ { ']', 1, '下一' }, { '[', -1, '上一' } }) do
    for _, suffix in ipairs({ 'r', 'R' }) do
      local key = direction[1] .. suffix
      local writes = suffix == 'R'
      if vim.fn.maparg(key, 'n') == '' then
        vim.keymap.set('n', key, function()
          local step, count = direction[2], vim.v.count1
          if not navigate then return M.jump(step, writes) end
          navigate(function() M.jump(step, writes, count) end, '引用跳轉', 'documentHighlight')
        end,
          { desc = direction[3] .. (writes and '處寫入' or '處引用') })
      end
    end
  end
end

return M
