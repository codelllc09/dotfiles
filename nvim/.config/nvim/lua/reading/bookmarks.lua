-- 按仓库分开存放，不占用 Vim 的字母标记。extmark 跟随行移动，保存文件时同步位置。
local M = {}
local api, fn = vim.api, vim.fn
local ns = api.nvim_create_namespace('reading.bookmarks')
local directory = fn.stdpath('state') .. '/reading'

local function project(buf)
  local file = api.nvim_buf_get_name(buf)
  local root = vim.fs.root(buf, '.git') or vim.fs.dirname(file)
  if not root or root == '' then root = fn.getcwd() end
  return directory .. '/' .. fn.sha256(root) .. '.json'
end

local function load_marks(path)
  if fn.filereadable(path) == 0 then return {} end
  local ok, marks = pcall(vim.json.decode, table.concat(fn.readfile(path), '\n'))
  if ok and type(marks) == 'table' and vim.islist(marks) and vim.iter(marks):all(function(mark)
    return type(mark) == 'table' and type(mark.file) == 'string' and type(mark.label) == 'string'
      and type(mark.pos) == 'table' and type(mark.pos[1]) == 'number' and type(mark.pos[2]) == 'number'
  end) then return marks end
  vim.notify('书签文件损坏，已保留原文件：' .. path, vim.log.levels.ERROR)
end

local function place(buf, mark)
  local id = api.nvim_buf_set_extmark(buf, ns, mark.pos[1] - 1, mark.pos[2], {
    sign_text = '◆', sign_hl_group = 'DiagnosticHint', priority = 5, strict = false,
  })
  mark.id = id
end

local function restore(buf)
  if vim.bo[buf].buftype ~= '' or api.nvim_buf_get_name(buf) == '' then return end
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local path = project(buf)
  local local_marks = {}
  for _, mark in ipairs(load_marks(path) or {}) do
    if mark.file == api.nvim_buf_get_name(buf) then
      place(buf, mark)
      local_marks[#local_marks + 1] = mark
    end
  end
  vim.b[buf].reading_marks = local_marks
end

local function current(buf)
  local result = {}
  for _, mark in ipairs(vim.b[buf].reading_marks or {}) do
    local pos = api.nvim_buf_get_extmark_by_id(buf, ns, mark.id, {})
    if #pos > 0 then
      mark.pos = { pos[1] + 1, pos[2] }
      result[#result + 1] = mark
    end
  end
  return result
end

local function save(buf, marks)
  local path = project(buf)
  local all = load_marks(path)
  if not all then return end
  local file = api.nvim_buf_get_name(buf)
  all = vim.tbl_filter(function(mark) return mark.file ~= file end, all)
  for _, mark in ipairs(marks) do
    all[#all + 1] = { file = file, label = mark.label, pos = mark.pos }
  end
  fn.mkdir(directory, 'p', tonumber('700', 8))
  local tmp = path .. '.' .. fn.getpid()
  if fn.writefile({ vim.json.encode(all) }, tmp) ~= 0 or fn.rename(tmp, path) ~= 0 then
    fn.delete(tmp)
    return vim.notify('无法保存书签：' .. path, vim.log.levels.ERROR)
  end
  vim.b[buf].reading_marks = marks
end

function M.edit()
  local buf = api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if vim.bo.buftype ~= '' or file == '' then return vim.notify('请先打开一个文件') end
  local pos = api.nvim_win_get_cursor(0)
  local marks = current(buf)
  local index
  for i, mark in ipairs(marks) do
    if mark.pos[1] == pos[1] then index = i end
  end
  local old = marks[index]
  Snacks.input({
    prompt = old and '修改书签 · 清空删除' or '新书签 · 可留空',
    default = old and old.label or '',
    win = { keys = { i_esc = { '<Esc>', 'cancel', mode = 'i' } } },
  }, function(label)
    if not label or not api.nvim_buf_is_loaded(buf) then return end
    label = vim.trim(label)
    if old then
      api.nvim_buf_del_extmark(buf, ns, old.id)
      table.remove(marks, index)
    end
    if not old or label ~= '' then
      local mark = { file = file, pos = pos, label = label ~= '' and label or '书签' }
      place(buf, mark)
      marks[#marks + 1] = mark
    end
    save(buf, marks)
  end)
end

function M.list(picker)
  local items = {}
  local loaded = {}
  for _, mark in ipairs(load_marks(project(0)) or {}) do
    local buf = fn.bufnr(mark.file)
    if buf ~= -1 and api.nvim_buf_is_loaded(buf) and vim.b[buf].reading_marks then
      if not loaded[buf] then vim.list_extend(items, current(buf)) end
      loaded[buf] = true
    elseif fn.filereadable(mark.file) == 1 then
      items[#items + 1] = mark
    end
  end
  for _, mark in ipairs(items) do mark.text = mark.label .. ' ' .. mark.file end
  if #items == 0 then return vim.notify('还没有书签，按空格 rm 添加') end
  return picker(nil, '项目书签', { items = items, format = 'file' })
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
