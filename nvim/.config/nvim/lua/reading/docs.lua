local M = {}
local api, fn = vim.api, vim.fn

-- 只提交连续的正文段落，签名、示例和代码围栏始终从原文取。
function M.parse(lines)
  local parts, texts, para = {}, {}, {}
  local function flush()
    if #para == 0 then return end
    local text = table.concat(para, '\n')
    parts[#parts + 1] = { lines = para, text = text }
    texts[#texts + 1] = text
    para = {}
  end
  local fence, example
  for _, line in ipairs(lines) do
    local stripped = vim.trim(line)
    local marker = stripped:match('^(```+)') or stripped:match('^(~~~+)')
    if stripped == '' or marker then example = false end
    if not fence and stripped:match('^>>>') then example = true end
    if marker or fence or example or line:find('^    ') or line:find('^\t')
      or not stripped:find('%a%a%a') or stripped:match('^def ') or stripped:match('^%(%w+%) ') then
      flush()
      parts[#parts + 1] = { lines = { line } }
      if not fence then fence = marker
      elseif marker and vim.startswith(marker, fence) and marker == stripped then fence = nil end
    else
      para[#para + 1] = line
    end
  end
  flush()
  return parts, texts
end

-- 一个源码窗口最多关联一个侧栏。手动 rk 才允许发送未缓存的正文。
local panels = {}

local function valid(doc)
  return doc.win and api.nvim_win_is_valid(doc.win) and api.nvim_win_get_buf(doc.win) == doc.buf
end

local function paint(doc, reset)
  if not valid(doc) then return end
  local chinese = doc.translated and not doc.original
  local output = {}
  for _, part in ipairs(doc.parts) do
    local s = chinese and doc.translated[part.text]
    vim.list_extend(output, s and vim.split(s, '\n', { plain = true }) or part.lines)
  end
  local row = reset and 1 or api.nvim_win_get_cursor(doc.win)[1]
  vim.bo[doc.buf].modifiable = true
  api.nvim_buf_set_lines(doc.buf, 0, -1, false, output)
  vim.bo[doc.buf].modifiable = false
  local title = ' ' .. doc.symbol .. (chinese and ' · 中文 ' or ' · 原文 ')
  if doc.pinned then
    local state = doc.follow and '跟隨' or '鎖定'
    local hint = 'f 切換  o 中英  q 關閉 '
    if fn.strdisplaywidth(title .. state .. hint) + 4 > api.nvim_win_get_width(doc.win) then
      hint = 'f o q '
    end
    vim.wo[doc.win][0].winbar = title:gsub('%%', '%%%%') .. '· ' .. state .. '%=' .. hint
  else
    api.nvim_win_set_config(doc.win, { title = title, footer = ' o 中英  ·  p 固定並跟隨  ·  q 關閉 ' })
  end
  api.nvim_win_set_cursor(doc.win, { math.min(row, #output), 0 })
end

local function update(doc, source, symbol, lines, cache_only)
  local parts, texts = M.parse(lines)
  doc.parts, doc.symbol, doc.translated = parts, symbol, nil
  paint(doc, true)
  require('reading.notes').translate_docs(source, texts, function(answers)
    if doc.parts ~= parts then return end
    doc.translated = answers
    paint(doc)
  end, cache_only)
end

local function hover(client, buf, callback)
  local pos = vim.lsp.util.make_position_params(0, client.offset_encoding)
  local symbol = fn.expand('<cword>')
  local ok, id = client:request('textDocument/hover', pos, function(err, result)
    local lines = not err and result and result.contents and vim.lsp.util.convert_input_to_markdown_lines(result.contents)
    callback(symbol, lines and #lines > 0 and lines or nil)
  end, buf)
  if ok then return function() client:cancel_request(id) end end
end

local function stop(doc)
  doc.sequence = doc.sequence + 1
  if doc.timer and not doc.timer:is_closing() then doc.timer:close() end
  if doc.cancel then doc.cancel() end
  doc.timer, doc.cancel = nil, nil
end

local function follow(doc)
  if not doc.follow or api.nvim_get_current_win() ~= doc.origin then return end
  stop(doc)
  if vim.bo.buftype ~= '' or vim.bo.filetype == 'bigfile' or fn.mode() ~= 'n' then return end
  local buf, pos = api.nvim_get_current_buf(), api.nvim_win_get_cursor(0)
  local seq, tick = doc.sequence, api.nvim_buf_get_changedtick(buf)
  local function active()
    return seq == doc.sequence and doc.follow and valid(doc) and api.nvim_get_current_win() == doc.origin
      and api.nvim_get_current_buf() == buf and api.nvim_buf_get_changedtick(buf) == tick
      and vim.deep_equal(pos, api.nvim_win_get_cursor(0)) and fn.mode() == 'n'
  end
  doc.timer = vim.defer_fn(function()
    if not active() or fn.match(api.nvim_get_current_line():sub(pos[2] + 1), [[^\k]]) < 0 then return end
    local client = vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/hover' })[1]
    if not client then return end
    doc.cancel = hover(client, buf, function(symbol, lines)
      if not active() then return end
      doc.cancel = nil
      if lines then update(doc, buf, symbol, lines, true) end
    end)
  end, 340)
end

local function style(doc)
  local wo = vim.wo[doc.win][0]
  wo.number, wo.relativenumber, wo.signcolumn = false, false, 'no'
  wo.wrap, wo.linebreak, wo.conceallevel, wo.concealcursor = true, true, 2, 'n'
  wo.foldenable, wo.list, wo.cursorline = false, false, false
end

local function close(doc)
  if valid(doc) then
    if #api.nvim_tabpage_list_wins(0) == 1 then vim.cmd.enew() else api.nvim_win_close(doc.win, true) end
  end
end

function M.close_panel()
  local doc = panels[api.nvim_get_current_win()]
  if not doc or not valid(doc) then return false end
  close(doc)
  return true
end

local function pin(doc)
  if doc.pinned or not api.nvim_win_is_valid(doc.origin) then return end
  local floating = doc.win
  local width = math.min(60, math.max(1, math.floor(api.nvim_win_get_width(doc.origin) * 0.36)))
  doc.win = api.nvim_open_win(doc.buf, false, { split = 'right', win = doc.origin, width = width })
  doc.pinned, doc.follow = true, true
  panels[doc.origin] = doc
  if floating then
    api.nvim_win_set_cursor(doc.win, api.nvim_win_get_cursor(floating))
    api.nvim_win_close(floating, true)
    api.nvim_set_current_win(doc.origin)
  end
  style(doc)
  if doc.parts then paint(doc) end
  local group = api.nvim_create_augroup('ReadingFollow' .. doc.buf, { clear = true })
  api.nvim_create_autocmd({ 'CursorMoved', 'BufEnter', 'InsertLeave', 'LspAttach', 'WinEnter' }, {
    group = group, callback = function() follow(doc) end,
  })
  local function detach()
    stop(doc)
    if panels[doc.origin] == doc then panels[doc.origin] = nil end
    api.nvim_del_augroup_by_id(group)
  end
  api.nvim_create_autocmd('BufWinLeave', { group = group, buffer = doc.buf, once = true, callback = detach })
  api.nvim_create_autocmd('WinClosed', {
    group = group, pattern = tostring(doc.origin), callback = function()
      doc.follow = false
      detach()
      if valid(doc) then paint(doc) end
    end,
  })
end

local function new_panel(origin, height, pinned)
  local doc = { origin = origin, buf = api.nvim_create_buf(false, true), sequence = 0 }
  local bo = vim.bo[doc.buf]
  bo.bufhidden, bo.modeline, bo.undolevels = 'wipe', false, -1
  if pinned then
    pin(doc)
  else
    local width = math.min(82, vim.o.columns - 6)
    height = math.min(height + 1, math.floor(vim.o.lines * 0.68))
    doc.win = api.nvim_open_win(doc.buf, true, {
      relative = 'editor', width = width, height = height, border = 'rounded',
      row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
      col = math.floor((vim.o.columns - width) / 2) - 1, style = 'minimal',
    })
    style(doc)
  end
  pcall(vim.treesitter.start, doc.buf, 'markdown')
  local function map(key, cb) vim.keymap.set('n', key, cb, { buffer = doc.buf, nowait = true }) end
  map('o', function()
    if not doc.translated then return vim.notify('當前只有原文') end
    doc.original = not doc.original
    paint(doc)
  end)
  map('p', function() pin(doc) end)
  map('f', function()
    if not doc.pinned then return pin(doc) end
    if not api.nvim_win_is_valid(doc.origin) then return end
    stop(doc)
    doc.follow = not doc.follow
    paint(doc)
    api.nvim_set_current_win(doc.origin)
  end)
  map('q', function() close(doc) end)
  map('<Esc>', function() close(doc) end)
  return doc
end

function M.open(buf, client, active, pinned)
  local origin = api.nvim_get_current_win()
  if pinned then
    local doc = new_panel(origin, 1, true)
    doc.parts, doc.symbol = { { lines = { '移動到符號上查看文檔' } } }, '文檔'
    paint(doc, true)
    follow(doc)
    return
  end
  local existing = panels[origin]
  if existing then stop(existing) end
  local seq = existing and existing.sequence
  local cancel = hover(client, buf, function(symbol, lines)
    if existing then
      if seq ~= existing.sequence or not valid(existing) then return end
      existing.cancel = nil
    end
    if not active() then return end
    if not lines then return vim.notify('這裏沒有快速文檔') end
    local doc = existing or new_panel(origin, #lines, false)
    -- Pi 的确认、项目授权和进度标记都应使用源码窗口。
    api.nvim_win_call(origin, function()
      doc.original = false
      update(doc, buf, symbol, lines, false)
    end)
  end)
  if existing then existing.cancel = cancel end
end

return M
