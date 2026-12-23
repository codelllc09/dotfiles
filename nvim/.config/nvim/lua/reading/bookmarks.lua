-- 按仓库分开存放，不占用 Vim 的字母标记。extmark 跟随行移动，保存文件时同步位置。
local M = {}
local api, fn = vim.api, vim.fn
local ui = require('reading.ui')
local paths = require('reading.paths')
local ns = api.nvim_create_namespace('reading.bookmarks')
local directory = fn.stdpath('state') .. '/reading'

-- 沿用已保存的默认分组键，只转换界面文字。
local function route_name(route)
  return route == '默认' and '默認' or route
end

local function project(buf)
  local file = api.nvim_buf_get_name(buf)
  local root = vim.fs.root(buf, '.git') or vim.fs.dirname(file)
  if not root or root == '' then root = fn.getcwd() end
  return directory .. '/' .. fn.sha256(paths.key(root)) .. '.json'
end

local function load_marks(path)
  if fn.filereadable(path) == 0 then return {} end
  local ok, marks = pcall(vim.json.decode, table.concat(fn.readfile(path), '\n'))
  if ok and type(marks) == 'table' and vim.islist(marks) and vim.iter(marks):all(function(mark)
    return type(mark) == 'table' and type(mark.file) == 'string' and type(mark.label) == 'string'
      and type(mark.pos) == 'table' and type(mark.pos[1]) == 'number' and type(mark.pos[2]) == 'number'
      and (mark.route == nil or type(mark.route) == 'string')
      and (mark.order == nil or type(mark.order) == 'number')
  end) then
    for i, mark in ipairs(marks) do
      mark.route = mark.route or '默认'
      mark.order = mark.order or i
    end
    return marks
  end
  vim.notify('書籤文件損壞，已保留原文件：' .. path, vim.log.levels.ERROR)
end

-- 删至文件尾时 extmark 允许落在最后一行之后，光标不允许。保留锚点供撤销恢复。
local function clamp(buf, mark)
  local last = api.nvim_buf_line_count(buf)
  if mark.pos[1] > last then mark.pos = { last, 0 } end
end

local function place(buf, mark)
  clamp(buf, mark)
  local id = api.nvim_buf_set_extmark(buf, ns, mark.pos[1] - 1, mark.pos[2], {
    sign_text = '◆', sign_hl_group = 'DiagnosticHint', priority = 5, strict = false,
  })
  mark.id = id
end

local function restore(buf)
  if vim.bo[buf].buftype ~= '' then return end
  local key = paths.key(api.nvim_buf_get_name(buf))
  if key == '' then return end
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local path = project(buf)
  local local_marks = {}
  for _, mark in ipairs(load_marks(path) or {}) do
    if paths.key(mark.file) == key then
      place(buf, mark)
      local_marks[#local_marks + 1] = mark
    end
  end
  vim.b[buf].reading_marks = local_marks
end

local function current(buf, raw)
  local result = {}
  for _, mark in ipairs(vim.b[buf].reading_marks or {}) do
    local pos = api.nvim_buf_get_extmark_by_id(buf, ns, mark.id, {})
    if #pos > 0 then
      mark.pos = { pos[1] + 1, pos[2] }
      if not raw then clamp(buf, mark) end
      result[#result + 1] = mark
    end
  end
  return result
end

local function write(path, all)
  fn.mkdir(directory, 'p', tonumber('700', 8))
  local tmp = path .. '.' .. fn.getpid()
  if fn.writefile({ vim.json.encode(all) }, tmp) ~= 0 or fn.rename(tmp, path) ~= 0 then
    fn.delete(tmp)
    return vim.notify('無法保存書籤：' .. path, vim.log.levels.ERROR)
  end
  return true
end

-- 未保存时新增书签：只把差异块以外的行映回磁盘，重复行按上下文对齐。
local function disk_position(buf, file, pos)
  local limit = 512 * 1024
  local stat = vim.uv.fs_stat(file)
  if not stat or stat.type ~= 'file' or stat.size > limit
    or api.nvim_buf_get_offset(buf, api.nvim_buf_line_count(buf)) > limit then return pos end
  local ok, lines = pcall(fn.readfile, file)
  if not ok then return pos end
  local disk = table.concat(lines, '\n') .. '\n'
  local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), '\n') .. '\n'
  local delta = 0
  for _, change in ipairs(vim.text.diff(disk, text, { result_type = 'indices' })) do
    local _, removed, first, added = unpack(change)
    if added == 0 then first = first + 1 end -- 纯删除的起点是前一行
    if pos[1] < first then break end
    if pos[1] < first + added then return pos end
    delta = delta + removed - added
  end
  return { pos[1] + delta, pos[2] }
end

local function save(buf, marks)
  local path = project(buf)
  local all = load_marks(path)
  if not all then return end
  local file = api.nvim_buf_get_name(buf)
  local key = paths.key(file)
  local last, saved = 0, {}
  for _, mark in ipairs(all) do
    last = math.max(last, mark.order)
    if paths.key(mark.file) == key then saved[mark.order] = mark.pos end
  end
  all = vim.tbl_filter(function(mark) return paths.key(mark.file) ~= key end, all)
  for _, mark in ipairs(marks) do
    if not mark.order then last = last + 1; mark.order = last end
    -- 编辑书签不应提交未保存的源文件位移。写入源文件时再同步 extmark。
    local pos = mark.pos
    if vim.bo[buf].modified then pos = saved[mark.order] or disk_position(buf, file, pos) end
    all[#all + 1] = { file = file, label = mark.label, pos = pos, route = mark.route, order = mark.order }
  end
  if write(path, all) then vim.b[buf].reading_marks = marks end
end

function M.edit(id)
  local buf = api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if vim.bo.buftype ~= '' or file == '' then return vim.notify('請先打開一個文件') end
  local pos = api.nvim_win_get_cursor(0)
  local marks = current(buf, true)
  local index, matches = nil, {}
  for i, mark in ipairs(marks) do
    if mark.pos[1] == pos[1] and (not id or mark.id == id) then
      index = i
      matches[#matches + 1] = mark
    end
  end
  if id and not index then return end
  if #matches > 1 then
    return vim.ui.select(matches, {
      prompt = '選擇要編輯的書籤',
      format_item = function(mark) return '[' .. route_name(mark.route) .. '] ' .. mark.label end,
    }, function(mark)
      if mark and api.nvim_get_current_buf() == buf then M.edit(mark.id) end
    end)
  end
  local old = marks[index]
  Snacks.input({
    prompt = old and '修改 [分組] 書籤 · 清空刪除' or '新書籤 · 可選 [分組] 名稱',
    default = old and ((old.route ~= '默认' and '[' .. old.route .. '] ' or '') .. old.label) or '',
    win = { keys = { i_esc = { '<Esc>', 'cancel', mode = 'i' } } },
  }, function(label)
    if not label or not api.nvim_buf_is_loaded(buf) then return end
    label = vim.trim(label)
    if old then
      api.nvim_buf_del_extmark(buf, ns, old.id)
      table.remove(marks, index)
    end
    if not old or label ~= '' then
      local route, rest = label:match('^%[([^%]]+)%]%s*(.*)$')
      label = rest or label
      route = route and vim.trim(route) or ''
      local mark = { file = file, pos = pos, label = label ~= '' and label or '書籤',
        route = route ~= '' and route or '默认', order = old and old.order }
      place(buf, mark)
      marks[#marks + 1] = mark
    end
    save(buf, marks)
  end)
end

-- 只交换同组书签的顺序，未保存的源文件仍由 extmark 跟踪位置。
local function swap(path, first, second)
  local all = load_marks(path)
  if not all then return end
  local function exchange(marks)
    local count = 0
    for _, m in ipairs(marks) do
      if m.order == first.order and paths.key(m.file) == paths.key(first.file) then
        m.order, count = second.order, count + 1
      elseif m.order == second.order and paths.key(m.file) == paths.key(second.file) then
        m.order, count = first.order, count + 1
      end
    end
    return count
  end
  if exchange(all) ~= 2 then return vim.notify('書籤已變化，請重新打開') end
  if not write(path, all) then return end
  for file in pairs({ [first.file] = true, [second.file] = true }) do
    local buf = fn.bufnr(file)
    if buf > 0 and vim.b[buf].reading_marks then
      local marks = vim.b[buf].reading_marks
      exchange(marks)
      vim.b[buf].reading_marks = marks
    end
  end
  first.order, second.order = second.order, first.order
  return true
end

function M.list(picker)
  local path = project(0)
  local items = {}
  local loaded = {}
  local resolve = ui.saved_resolver()
  for _, mark in ipairs(load_marks(path) or {}) do
    local buf = fn.bufnr(mark.file)
    if buf ~= -1 and api.nvim_buf_is_loaded(buf) and vim.b[buf].reading_marks then
      if not loaded[buf] then vim.list_extend(items, current(buf)) end
      loaded[buf] = true
    elseif fn.filereadable(mark.file) == 1 then
      mark.resolve = resolve
      items[#items + 1] = mark
    end
  end
  if #items == 0 then return vim.notify('還沒有書籤，按空格 rm 添加') end
  local routes, index = {}, 0
  local function sort()
    table.sort(items, function(a, b)
      if a.route ~= b.route then return a.route < b.route end
      return a.order < b.order
    end)
    local previous, seq
    for _, mark in ipairs(items) do
      if previous ~= mark.route then previous, seq = mark.route, 0 end
      seq = seq + 1
      mark.seq = seq
      mark.text = table.concat({ route_name(mark.route), mark.label, mark.file }, ' ')
    end
  end
  sort()
  for _, mark in ipairs(items) do
    if routes[#routes] ~= mark.route then routes[#routes + 1] = mark.route end
  end
  local function move(p, item, delta)
    if not item then return end
    for i, mark in ipairs(items) do
      if item == mark then
        local other = items[i + delta]
        if other and other.route == item.route and swap(path, item, other) then
          sort()
          ui.refresh(p, item)
        end
        return
      end
    end
  end
  return picker(nil, '項目書籤', {
    preview = ui.preview,
    finder = function()
      return vim.tbl_filter(function(item) return index == 0 or item.route == routes[index] end, items)
    end,
    matcher = { sort = false },
    format = function(item)
      return { { route_name(item.route) .. '  ', 'DiagnosticHint' }, { ('%02d  '):format(item.seq), 'Comment' },
        { item.label .. '  ', 'Normal' }, { fn.fnamemodify(item.file, ':t') .. ':' .. item.pos[1], 'Directory' } }
    end,
    actions = {
      route = function(p)
        index = (index + 1) % (#routes + 1)
        p.title = '項目書籤 · ' .. (route_name(routes[index]) or '全部')
        ui.refresh(p)
      end,
      move_up = function(p, item) move(p, item, -1) end,
      move_down = function(p, item) move(p, item, 1) end,
    },
    win = ui.keys({ ['<Tab>'] = 'route', ['<C-Up>'] = 'move_up', ['<C-Down>'] = 'move_down' }),
    layout = ui.layout('Tab 分組  ·  Ctrl+↑↓ 調整順序  ·  ↵ 進入'),
  })
end

local group = api.nvim_create_augroup('ReadingBookmarks', { clear = true })
api.nvim_create_autocmd('BufReadPost', {
  group = group,
  callback = function(ev)
    if fn.isdirectory(directory) == 1 then restore(ev.buf) end
  end,
})
api.nvim_create_autocmd('BufWritePost', {
  group = group,
  callback = function(ev)
    if not vim.tbl_isempty(vim.b[ev.buf].reading_marks or {}) then save(ev.buf, current(ev.buf)) end
  end,
})

return M
