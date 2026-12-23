-- 阅读停留点只存在当前会话。合并原生跳转栈，按当前位置去重。
local M = {}
local api, fn = vim.api, vim.fn
local paths = require('reading.paths')
local visits = {}
local ns = api.nvim_create_namespace('reading.history')

local function position(v)
  if not v.anchor or not api.nvim_buf_is_loaded(v.source) then return v.pos end
  local pos = api.nvim_buf_get_extmark_by_id(v.source, ns, v.anchor, {})
  if #pos > 0 then v.pos = { pos[1] + 1, pos[2] } end
  return v.pos
end

local function forget(index)
  local v = table.remove(visits, index)
  if v.anchor and api.nvim_buf_is_loaded(v.source) then api.nvim_buf_del_extmark(v.source, ns, v.anchor) end
end

local function snippet(buf, row)
  if not api.nvim_buf_is_loaded(buf) then return '' end
  local lines = api.nvim_buf_get_lines(buf, math.max(0, row - 2), row + 1, false)
  for i, line in ipairs(lines) do lines[i] = fn.strcharpart(vim.trim(line), 0, 400) end
  return table.concat(lines, ' ')
end

local function scope(buf, pos)
  local reading, scopes = require('reading'), {}
  for _, node in ipairs(reading.scopes({ bufnr = buf, pos = { pos[1] - 1, pos[2] } })) do
    local name = reading.declaration_name(node)
    if name then table.insert(scopes, 1, vim.treesitter.get_node_text(name, buf)) end
    if #scopes == 2 then break end
  end
  return table.concat(scopes, '.')
end

local function anchor(buf, pos)
  return api.nvim_buf_set_extmark(buf, ns, pos[1] - 1, pos[2], { strict = false })
end

local function record()
  if vim.bo.buftype ~= '' or vim.bo.filetype == 'bigfile' or vim.fn.mode() ~= 'n'
    or vim.w.snacks_picker_preview or api.nvim_win_get_config(0).relative ~= '' then return end
  local buf = api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if file == '' or file:find('://', 1, true) then return end
  local pos, key = api.nvim_win_get_cursor(0), paths.key(file)
  for i, old in ipairs(visits) do
    if paths.key(old.file) == key and position(old)[1] == pos[1] then forget(i); break end
  end
  table.insert(visits, 1, {
    source = buf, anchor = anchor(buf, pos),
    file = file, pos = pos, scope = scope(buf, pos), context = snippet(buf, pos[1]),
    line = fn.strcharpart(vim.trim(api.nvim_get_current_line()), 0, 400), time = os.date('%H:%M'),
  })
  if #visits > 80 then forget(#visits) end
end

function M.list(picker)
  local items, seen = {}, {}
  local resolve = require('reading.ui').saved_resolver()
  local function add(item)
    local id = paths.key(item.file) .. ':' .. item.pos[1]
    if seen[id] then return end
    seen[id] = true
    local b = fn.bufnr(item.file)
    if b > 0 and api.nvim_buf_is_loaded(b) then
      if vim.bo[b].buftype ~= '' or item.pos[1] > api.nvim_buf_line_count(b) then return end
      item.buf = b
      if not item.context and vim.bo[b].filetype ~= 'bigfile' then
        item.scope, item.context = scope(b, item.pos), snippet(b, item.pos[1])
      end
    elseif fn.filereadable(item.file) == 0 then
      return
    else
      item.resolve = resolve
    end
    item.text = table.concat({ item.file, item.scope or '', item.context or item.line or '' }, ' ')
    items[#items + 1] = item
  end
  for _, v in ipairs(visits) do
    position(v)
    add(vim.deepcopy(v))
  end
  local jumps = require('snacks.picker.source.vim').jumps()
  for _, jump in ipairs(jumps) do
    if jump.file and jump.file ~= '' and jump.pos then
      add({ file = jump.file, pos = jump.pos, line = jump.line or '' })
    end
  end
  if #items == 0 then return vim.notify('暫無閱讀或跳轉記錄') end
  picker(nil, '閱讀與跳轉歷史', {
    items = items,
    format = function(item)
      return { { (item.time or ' 跳轉') .. '  ', 'Comment' },
        { fn.fnamemodify(item.file, ':t') .. ':' .. item.pos[1] .. '  ', 'Directory' },
        { (item.scope or '') .. '  ', 'Function' }, { vim.trim(item.line), 'Normal' } }
    end,
    layout = require('reading.ui').layout('搜文件、函數或上下文  ·  ↵ 返回'),
  })
end

function M.setup()
  local group = api.nvim_create_augroup('ReadingHistory', { clear = true })
  api.nvim_create_autocmd({ 'CursorHold', 'BufLeave' }, { group = group, callback = record })
  api.nvim_create_autocmd('BufReadPost', { group = group, callback = function(ev)
    local key = paths.key(api.nvim_buf_get_name(ev.buf))
    for _, v in ipairs(visits) do
      if not v.anchor and paths.key(v.file) == key and v.pos[1] <= api.nvim_buf_line_count(ev.buf) then
        v.source, v.anchor = ev.buf, anchor(ev.buf, v.pos)
      end
    end
  end })
  api.nvim_create_autocmd('BufUnload', { group = group, callback = function(ev)
    for _, v in ipairs(visits) do
      if v.source == ev.buf then
        position(v)
        v.anchor = nil
      end
    end
  end })
end

return M
