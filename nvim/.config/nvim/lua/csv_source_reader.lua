-- 表格文本原文阅读。正文始终来自文件缓冲区，列间留白和列号只用于显示。
local M = {}
local api = vim.api
local ns = api.nvim_create_namespace('csv_source_reader')
local readers = {}
local page_size = 500
local file_formats = { csv = 'auto', tsv = 'tab', tab = 'tab', psv = 'pipe' }
local field_patterns = {
  comma = '[",]',
  tab = '["\t]',
  semicolon = '[";]',
  pipe = '["|]',
  ['plain-tab'] = '\t',
}
local dark = { '89b4fa', 'f5c2e7', 'a6e3a1', 'fab387', 'cba6f7', '94e2d5', 'f9e2af', '74c7ec', 'f38ba8', 'b4befe', 'f5e0dc' }
local light = { '1e66a4', '96316f', '386620', '934511', '722e9c', '176964', '755b0c', '166780', 'ae2d50', '51459a', '864735' }

local function group(col, header)
  return (header and 'CsvReaderHeader' or 'CsvReaderCol') .. ((col - 1) % #dark + 1)
end

local function colors()
  for i, color in ipairs(vim.o.background == 'light' and light or dark) do
    api.nvim_set_hl(0, group(i), { fg = '#' .. color })
    api.nvim_set_hl(0, group(i, true), { fg = '#' .. color, bold = true })
  end
  api.nvim_set_hl(0, 'CsvReaderSeparator', { link = 'Comment' })
end

-- start/finish are zero-based byte offsets. Keep quotes and separators in the source.
local function fields(line, pattern, col, quoted, visit)
  local first, pos = 1, 1
  while true do
    local at = line:find(pattern, pos)
    if not at then break end
    pos = at + 1
    if line:sub(at, at) == '"' then
      if quoted and line:sub(pos, pos) == '"' then
        pos = pos + 1
      elseif quoted or at == first then
        quoted = not quoted
      end
    elseif not quoted then
      if visit then visit(col, first - 1, at - 1, true) end
      first, col = pos, col + 1
    end
  end
  if visit then visit(col, first - 1, #line, false) end
  if quoted then return col, true end
  return 1, false
end

local function file_format(buf)
  return file_formats[vim.fn.fnamemodify(api.nvim_buf_get_name(buf), ':e'):lower()]
end

local function detect_pattern(buf)
  local sample = api.nvim_buf_get_lines(buf, 0, math.min(64, api.nvim_buf_line_count(buf)), false)
  local best, best_score = field_patterns.comma, -1
  for _, format in ipairs({ 'comma', 'tab', 'semicolon', 'pipe' }) do
    local pattern = field_patterns[format]
    local col, quoted, count, rows, first_count, same = 1, false, 0, 0, nil, 0
    for _, line in ipairs(sample) do
      col, quoted = fields(line, pattern, col, quoted, function(_, _, _, has_sep)
        if has_sep then count = count + 1 end
      end)
      if not quoted then
        rows = rows + 1
        first_count = first_count or count
        if count == first_count then same = same + 1 end
        count = 0
        if rows == 12 then break end
      end
    end
    local score = same / math.max(1, rows) * math.log(1 + (first_count or count))
    if score > best_score then best, best_score = pattern, score end
  end
  return best
end

-- Keep only page boundaries for the file. Parse and decorate pages shown in a window.
local function page_at(starts, line)
  local lo, hi = 1, #starts
  while lo < hi do
    local mid = math.floor((lo + hi + 1) / 2)
    if starts[mid] <= line then lo = mid else hi = mid - 1 end
  end
  return lo
end

local function fixed_fields(row, line, widths, win, lnum)
  local last_cell = vim.fn.virtcol({ lnum, #line + 1 }, true, win)[1] - 1
  local from, boundary = 0, 0
  for col, width in ipairs(widths) do
    boundary = boundary + width
    -- If a boundary falls inside a wide character, keep it whole in the next column.
    local to = boundary < last_cell and vim.fn.virtcol2col(win, lnum, boundary + 1) - 1 or #line
    if to > from then row[#row + 1] = { col = col, from = from, to = to } end
    if to == #line then break end
    from = to
  end
end

local function page_rows(s, page, win)
  local first = s.pages[page]
  local last = s.pages[page + 1] or s.line_count + 1
  local lines = api.nvim_buf_get_lines(s.buf, first - 1, last - 1, false)
  local rows, col, quoted = {}, 1, false
  for i, line in ipairs(lines) do
    -- Neovim uses Unix mode for mixed LF/CRLF files and keeps the CR byte.
    local row = {}
    if line:sub(-1) == '\r' then
      row.cr = #line - 1
      line = line:sub(1, -2)
    end
    if s.pattern then
      col, quoted = fields(line, s.pattern, col, quoted, function(c, from, to, sep)
        local raw = line:sub(from + 1, to + (sep and 1 or 0)):gsub('\t', ' ')
        local width = vim.fn.strdisplaywidth(raw)
        s.widths[c] = math.max(s.widths[c] or 0, width + 2, #tostring(c) + 2)
        row[#row + 1] = { col = c, from = from, to = to, sep = sep, width = width }
      end)
    else
      fixed_fields(row, line, s.widths, win, first + i - 1)
    end
    rows[i] = row
  end
  return rows
end

local function decorate(s, page, rows, offsets)
  for i, row in ipairs(rows) do
    local line = s.pages[page] + i - 2
    local function mark(at, opts)
      opts.priority = 220
      api.nvim_buf_set_extmark(s.buf, ns, line, at, opts)
    end
    local function padding(at, width)
      if width > 0 then
        mark(at, { virt_text = { { string.rep(' ', width) } }, virt_text_pos = 'inline' })
      end
    end
    if s.pattern then padding(0, offsets[row[1].col]) end
    if row.cr then mark(row.cr, { end_col = row.cr + 1, conceal = '' }) end
    for _, p in ipairs(row) do
      if p.from < p.to then
        mark(p.from, { end_col = p.to, hl_group = group(p.col, line == 0) })
      end
      if p.sep then
        mark(p.to, { end_col = p.to + 1, hl_group = 'CsvReaderSeparator' })
        padding(p.to + 1, s.widths[p.col] - p.width)
      end
    end
  end
end

local function render(s)
  local visible = {}
  for _, win in ipairs(vim.fn.win_findbuf(s.buf)) do
    local info = vim.fn.getwininfo(win)[1]
    local first = page_at(s.pages, info.topline)
    local last = page_at(s.pages, math.max(info.topline, info.botline))
    for page = first, last do
      if s.done or page < #s.pages then visible[page] = s.pattern and true or win end
    end
  end
  if vim.deep_equal(s.visible, visible) then return end
  local cached = {}
  for page, win in pairs(visible) do cached[page] = s.cache[page] or page_rows(s, page, win) end
  s.visible, s.cache = visible, cached
  s.offsets = {}
  local x = 0
  for i, width in ipairs(s.widths) do
    s.offsets[i], x = x, x + width
  end
  api.nvim_buf_clear_namespace(s.buf, ns, 0, -1)
  for page, rows in pairs(cached) do decorate(s, page, rows, s.offsets) end
  vim.cmd.redrawstatus()
end

-- Clip the ruler to the same horizontal viewport as the buffer and its number column.
function M.ruler()
  local win = tonumber(vim.g.statusline_winid) or api.nvim_get_current_win()
  local s = readers[api.nvim_win_get_buf(win)]
  if not s then return '' end
  local gutter = vim.fn.getwininfo(win)[1].textoff
  local left = api.nvim_win_call(win, function() return vim.fn.winsaveview().leftcol end)
  local right = left + api.nvim_win_get_width(win) - gutter
  local parts = { '%#LineNr#', gutter >= 4 and ('列号' .. string.rep(' ', gutter - 4)) or string.rep(' ', gutter) }
  for i, x in ipairs(s.offsets) do
    if x >= right then break end
    local finish = math.min(x + s.widths[i], right)
    if finish > left then
      local number = tostring(i)
      local label = #number <= s.widths[i] and number:sub(math.max(1, left - x + 1), finish - x) or ''
      parts[#parts + 1] = '%#' .. group(i) .. '#' .. label .. string.rep(' ', finish - math.max(left, x) - #label)
    end
  end
  return table.concat(parts)
end

local function index(s)
  if not s.pattern then
    for line = page_size + 1, s.line_count, page_size do s.pages[#s.pages + 1] = line end
    s.done = true
    render(s)
    return
  end
  local row, records, col, quoted = 0, 0, 1, false
  local function step()
    if readers[s.buf] ~= s then return end
    local stop = math.min(row + page_size, s.line_count)
    local lines = api.nvim_buf_get_lines(s.buf, row, stop, false)
    for _, line in ipairs(lines) do
      row = row + 1
      col, quoted = fields(line, s.pattern, col, quoted)
      if not quoted then
        records = records + 1
        if records % page_size == 0 and row < s.line_count then s.pages[#s.pages + 1] = row + 1 end
      end
    end
    s.done = row == s.line_count
    render(s)
    if not s.done then vim.schedule(step) end
  end
  step()
end

local winopts = {
  winbar = "%!v:lua.require'csv_source_reader'.ruler()", wrap = false, list = false,
  number = true, relativenumber = false, foldenable = false, conceallevel = 2, concealcursor = 'nvic',
  scrolloff = 0,
}

local function setup_window(s, win)
  if s.windows[win] then return end
  -- Splits inherit the reader's window options. Restore the source window's
  -- original options when leaving the reader in a newly created split.
  if vim.wo[win][0].winbar == winopts.winbar and s.split_options then
    s.windows[win] = s.split_options
    return
  end
  local saved = {}
  for key, value in pairs(winopts) do
    saved[key] = vim.wo[win][0][key]
    vim.wo[win][0][key] = value
  end
  s.windows[win] = saved
end

local function restore_window(s, win)
  local saved = s.windows[win]
  if not saved then return end
  for key, value in pairs(saved) do vim.wo[win][0][key] = value end
  s.windows[win] = nil
end

local function disable(buf)
  local s = readers[buf]
  if not s then return end
  readers[buf] = nil
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do restore_window(s, win) end
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for key, value in pairs(s.saved) do vim.bo[buf][key] = value end
end

local function enable(buf, format, widths)
  if readers[buf] or vim.bo[buf].buftype ~= '' then return end
  local s = { buf = buf, pages = { 1 }, widths = widths or {}, offsets = {},
    windows = {}, saved = {}, cache = {}, line_count = api.nvim_buf_line_count(buf) }
  local bufopts = { modifiable = false }
  if not widths then
    s.pattern = field_patterns[format or file_format(buf)] or detect_pattern(buf)
    bufopts.tabstop, bufopts.vartabstop = 1, ''
  end
  readers[buf] = s
  for key, value in pairs(bufopts) do
    s.saved[key] = vim.bo[buf][key]
    vim.bo[buf][key] = value
  end
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do setup_window(s, win) end
  index(s)
end

local function parse_widths(args)
  local widths, total = {}, 0
  for _, arg in ipairs(vim.split(args, ',', { plain = true })) do
    local width = tonumber(arg:match('^%s*(%d+)%s*$'))
    if not width or width < 1 or width >= vim.v.maxcol - total then
      error('请指定以逗号分隔的正整数列宽，例如 :FwfRead 6,12,10,18', 0)
    end
    widths[#widths + 1], total = width, total + width
  end
  return widths
end

function M.setup()
  if M.configured then return end
  M.configured = true
  local aug = api.nvim_create_augroup('CsvSourceReader', { clear = true })
  colors()
  api.nvim_create_autocmd('ColorScheme', { group = aug, callback = colors })
  api.nvim_create_autocmd('OptionSet', { group = aug, pattern = 'background', callback = colors })
  api.nvim_create_autocmd('OptionSet', { group = aug,
    pattern = { 'tabstop', 'vartabstop', 'ambiwidth', 'display' }, callback = function()
      for _, s in pairs(readers) do
        if not s.pattern then
          s.visible, s.cache = nil, {}
          render(s)
        end
      end
    end })
  api.nvim_create_autocmd('BufReadPre', { group = aug, callback = function(ev) disable(ev.buf) end })
  api.nvim_create_autocmd('BufReadPost', { group = aug, callback = function(ev)
    local format = file_format(ev.buf)
    if format then enable(ev.buf, format) end
  end })
  api.nvim_create_autocmd('WinNewPre', { group = aug, callback = function()
    local s = readers[api.nvim_get_current_buf()]
    if s then s.split_options = s.windows[api.nvim_get_current_win()] end
  end })
  api.nvim_create_autocmd({ 'BufWinEnter', 'WinEnter', 'WinScrolled', 'WinResized' }, {
    group = aug, callback = function()
      for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
        local s = readers[api.nvim_win_get_buf(win)]
        if s and api.nvim_win_get_config(win).relative == '' then
          setup_window(s, win)
          render(s)
        end
      end
    end })
  api.nvim_create_autocmd('BufWinLeave', { group = aug, callback = function(ev)
    if readers[ev.buf] then restore_window(readers[ev.buf], api.nvim_get_current_win()) end
  end })
  api.nvim_create_autocmd('BufUnload', { group = aug, callback = function(ev) disable(ev.buf) end })
  api.nvim_create_user_command('FwfRead', function(opts)
    local buf = api.nvim_get_current_buf()
    if opts.args == '' and readers[buf] and not readers[buf].pattern then
      disable(buf)
      return
    end
    local widths = parse_widths(opts.args)
    disable(buf)
    enable(buf, nil, widths)
  end, { nargs = '?', desc = '按显示格数阅读固定宽度表格' })
  local formats = vim.tbl_keys(field_patterns)
  table.sort(formats)
  api.nvim_create_user_command('CsvReadToggle', function(opts)
    local buf = api.nvim_get_current_buf()
    if opts.args == '' then
      if readers[buf] then disable(buf) else enable(buf) end
      return
    end
    if not field_patterns[opts.args] then error('可用格式：' .. table.concat(formats, ', '), 0) end
    disable(buf)
    enable(buf, opts.args)
  end, {
    nargs = '?',
    complete = function(lead)
      return vim.tbl_filter(function(format) return vim.startswith(format, lead) end, formats)
    end,
  })
  for name, delta in pairs({ CsvNextPage = 1, CsvPrevPage = -1 }) do
    api.nvim_create_user_command(name, function()
      local s = readers[api.nvim_get_current_buf()]
      if not s then return end
      local n = page_at(s.pages, vim.fn.line('.')) + delta
      if s.pages[n] then
        api.nvim_win_set_cursor(0, { s.pages[n], 0 })
        vim.cmd('normal! zt')
        render(s)
      end
    end, {})
  end
end

return M
