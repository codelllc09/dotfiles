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

local function show(source, symbol, lines)
  local origin = api.nvim_get_current_win()
  local parts, texts = M.parse(lines)
  local translated, original, pinned, win
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].modeline = false
  vim.bo[buf].undolevels = -1
  local width = math.min(82, vim.o.columns - 6)
  local height = math.min(#lines + 1, math.floor(vim.o.lines * 0.68))
  local function paint()
    if not api.nvim_buf_is_valid(buf) then return end
    local chinese = translated and not original
    local output = {}
    for _, part in ipairs(parts) do
      local s = chinese and translated[part.text]
      vim.list_extend(output, s and vim.split(s, '\n', { plain = true }) or part.lines)
    end
    local row = win and api.nvim_win_get_cursor(win)[1] or 1
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, output)
    vim.bo[buf].modifiable = false
    if not win then return end
    local title = ' ' .. symbol .. (chinese and ' · 中文 ' or ' · 原文 ')
    if pinned then
      vim.wo[win][0].winbar = title:gsub('%%', '%%%%') .. '%=o 切换  q 关闭 '
    else
      api.nvim_win_set_config(win, { title = title, footer = ' o 中英  ·  p 固定  ·  q 关闭 ' })
    end
    api.nvim_win_set_cursor(win, { math.min(row, #output), 0 })
  end
  require('reading.notes').translate_docs(source, texts, function(answers)
    translated = answers
    if win and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then paint() end
  end)
  paint()
  win = api.nvim_open_win(buf, true, {
    relative = 'editor', width = width, height = height, border = 'rounded',
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.floor((vim.o.columns - width) / 2) - 1, style = 'minimal',
  })
  local function style()
    local wo = vim.wo[win][0]
    wo.number, wo.relativenumber, wo.signcolumn = false, false, 'no'
    wo.wrap, wo.linebreak, wo.conceallevel, wo.concealcursor = true, true, 2, 'n'
    wo.foldenable, wo.list, wo.cursorline = false, false, false
    paint()
  end
  pcall(vim.treesitter.start, buf, 'markdown')
  style()
  local function map(key, cb) vim.keymap.set('n', key, cb, { buffer = buf, nowait = true }) end
  map('o', function()
    if not translated then return vim.notify('当前只有原文') end
    original = not original
    paint()
  end)
  map('p', function()
    if pinned or not api.nvim_win_is_valid(origin) then return end
    local floating = win
    win = api.nvim_open_win(buf, false, {
      split = 'right', win = origin, width = math.max(1, math.floor(api.nvim_win_get_width(origin) * 0.45)),
    })
    pinned = true
    api.nvim_win_set_cursor(win, api.nvim_win_get_cursor(floating))
    api.nvim_win_close(floating, true)
    style()
    api.nvim_set_current_win(origin)
  end)
  local function close()
    if #api.nvim_tabpage_list_wins(0) == 1 then vim.cmd.enew() else api.nvim_win_close(0, true) end
  end
  map('q', close)
  map('<Esc>', close)
end

function M.open(buf, client, active)
  local symbol = fn.expand('<cword>')
  local pos = vim.lsp.util.make_position_params(0, client.offset_encoding)
  client:request('textDocument/hover', pos, function(err, hover)
    if not active() then return end
    if err or not hover or not hover.contents then return vim.notify('这里没有快速文档') end
    local lines = vim.lsp.util.convert_input_to_markdown_lines(hover.contents)
    if #lines == 0 then return vim.notify('这里没有快速文档') end
    show(buf, symbol, lines)
  end, buf)
end

return M
