-- 用实际配置和本机语言服务测试。在 nvim/ 下用该语言的 flow 样例启动。
local api, fn = vim.api, vim.fn
local buf = api.nvim_get_current_buf()
local main = api.nvim_get_current_win()
local lang = vim.bo[buf].filetype
local base = lang == 'lua' and 14 or 9
local last = lang == 'lua' and 19 or lang == 'c' and 15 or 14

local function wait(label, predicate)
  assert(vim.wait(9000, predicate, 35), lang .. ' 超时，' .. label .. '\n' .. fn.execute('messages'):sub(-400))
end

local function keys(seq)
  api.nvim_feedkeys(vim.keycode(seq), 'mx', false)
  vim.wait(65)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

local function place(row, word)
  local col = assert(fn.getline(row):find(word, 1, true))
  api.nvim_win_set_cursor(0, { row, col - 1 })
  api.nvim_exec_autocmds('CursorMoved', { buffer = buf })
  return col
end

local function syntax_colors(win)
  return api.nvim_win_call(win, function()
    local colors = {}
    for token, group in pairs(vim.opt_local.winhighlight:get()) do
      if vim.startswith(group, 'ClassicVim') then colors[token] = group end
    end
    return colors
  end)
end

local function picker()
  local colors = syntax_colors(main)
  assert(next(colors), '主窗口缺少语法配色')
  local p
  wait('列表', function()
    p = Snacks.picker.get()[1]
    return p and p:current() and not p:is_active()
  end)
  wait('预览配色', function()
    local win = p.preview.win.win
    return win and api.nvim_win_is_valid(win) and vim.deep_equal(colors, syntax_colors(win))
  end)
  return p
end

local function hints()
  local result = {}
  if lang == 'python' then
    local ns = api.nvim_get_namespaces()['reading.hints']
    for _, m in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
      result[#result + 1] = m[4].virt_text[1][1]
    end
  else
    for _, m in ipairs(vim.lsp.inlay_hint.get({ bufnr = buf })) do
      local label = m.inlay_hint.label
      result[#result + 1] = type(label) == 'string' and label
        or table.concat(vim.tbl_map(function(part) return part.value end, label))
    end
  end
  return table.concat(result, ' ')
end

local function preview_buffers()
  local ui = require('reading.ui')
  local scratch = api.nvim_create_buf(false, false)
  local path = fn.tempname() .. '.py'
  api.nvim_buf_set_name(scratch, path)
  api.nvim_buf_set_lines(scratch, 0, -1, false, { 'def unsaved(): pass' })
  local tick = api.nvim_buf_get_changedtick(scratch)
  local items = {}
  for _, file in ipairs({ 'flow.ts', 'flow.c', path }) do
    items[#items + 1] = { file = fn.fnamemodify(file, ':p'), text = file, pos = { 1, 0 } }
  end
  local p = Snacks.picker.pick(nil, {
    items = items, preview = ui.preview, format = 'file', matcher = { sort_empty = false }, layout = ui.layout('Test'),
  })
  wait('预览首个临时文件', function() return p.preview.item == items[1] end)
  local first = p.preview.win.buf
  p.list:view(2, 1, true)
  wait('回收临时副本', function() return p.preview.item == items[2] and not api.nvim_buf_is_valid(first) end)
  p.list:view(3, 1, true)
  wait('预览未保存代码', function() return p.preview.win.buf == scratch end)
  p.list:view(1, 1, true)
  wait('切回代码预览', function() return p.preview.item == items[1] end)
  p:close()
  vim.wait(80)
  assert(api.nvim_buf_get_changedtick(scratch) == tick and vim.bo[scratch].modified)
  api.nvim_buf_delete(scratch, { force = true })
end

local function check()
  vim.o.columns, vim.o.lines = 112, 32
  local tick = api.nvim_buf_get_changedtick(buf)
  for _, key in ipairs({ ' rn', ' ru', ' rd', ' rp', ' rf', '[r', ']r', '[R', ']R' }) do
    assert(fn.maparg(key, 'n', false, true).desc, key)
  end
  local col = place(base, 'total')
  local function heading()
    return api.nvim_eval_statusline(vim.wo.winbar, { use_winbar = true }).str
  end
  assert(heading():find('checkout'), heading())
  keys(' rh')
  place(base + 1, 'total')
  assert(vim.wo.winbar == '')
  keys(' rh')
  place(base, 'total')
  assert(heading():find('checkout'), heading())
  keys(' rn')
  wait('参数和类型', function()
    local s = hints()
    return s:find('discount:') and s:find('quantity:') and (lang == 'c' or s:find(': number') or s:find(': int'))
  end)
  keys(' rn')
  wait('关闭提示', function() return hints() == '' end)
  assert(vim.opt_local.winhighlight:get().LspInlayHint ~= 'ReadingHint')
  keys(']R')
  wait('下一写入', function() return fn.line('.') == base + 1 end)
  local lhs = fn.col('.')
  keys(']r')
  wait('同一行的读取', function() return fn.line('.') == base + 1 and fn.col('.') > lhs end)
  keys('[R')
  assert(fn.col('.') == lhs)
  keys('[r')
  assert(fn.line('.') == base and fn.col('.') == col)
  keys(' rf')
  local p = picker()
  assert(p:current().owner == 'checkout' and p:current().count == 4)
  p:action('fold')
  wait('收起引用', function() return #p:items() == 1 end)
  p:action('unfold')
  wait('展开引用', function() return #p:items() == 5 end)
  p:action('role')
  wait('筛选声明', function() return p:current() and p:current().count < 4 end)
  p:close()
  vim.wait(100)

  place(last, 'checkout')
  keys(' rp')
  -- 第一条 hover 还未返回就移动，侧栏必须继续跟随且只显示新位置。
  place(base, 'apply')
  local panel
  wait('文档侧栏', function()
    for _, win in ipairs(api.nvim_list_wins()) do
      if vim.wo[win].winbar:find('跟隨') then panel = win; return true end
    end
  end)
  local function doc()
    return table.concat(api.nvim_buf_get_lines(api.nvim_win_get_buf(panel), 0, -1, false), '\n')
  end
  wait('首次移动', function() return doc():find('Subtract the discount') end)
  place(last, 'checkout')
  wait('切换文档', function() return doc():find('Add a delivery fee') end)
  keys('<C-w>lf')
  assert(vim.wo[panel].winbar:find('鎖定'))
  place(base, 'apply')
  vim.wait(510)
  assert(doc():find('Add a delivery fee'))
  keys('<C-w>lf')
  wait('解除锁定', function() return doc():find('Subtract the discount') end)
  keys(' rp')
  assert(not api.nvim_win_is_valid(panel))

  col = place(base + 2, 'total')
  keys(' ru')
  p = picker()
  assert(p.title:find('值從哪來') and #p:items() >= 7)
  p:action('fold')
  wait('收起来源', function() return #p:items() == 1 end)
  p:action('unfold')
  wait('展开来源', function() return #p:items() >= 7 end)
  p:action('unfold')
  wait('进入子项', function() return p:current() and p:current().pos[1] == base + 1 end)
  p:action('reverse')
  wait('反查', function() return p.title:find('值到哪去') and p:current() and p:current().pos[1] == base + 1 end)
  p:action('confirm')
  wait('进入源码', function() return api.nvim_get_current_buf() == buf and fn.line('.') == base + 1 end)
  keys('<C-o>')
  assert(fn.line('.') == base + 2 and fn.col('.') == col)
  keys(' rd')
  p = picker()
  assert(p.title:find('值到哪去') and vim.iter(p:items()):any(function(it) return it.name == 'amount' end))
  p:close()
  if lang == 'python' then preview_buffers() end
  assert(api.nvim_buf_get_changedtick(buf) == tick and not vim.bo[buf].modified)
end

local ok, err = xpcall(check, debug.traceback)
if not ok then print(err); vim.cmd('cq!') end
print(lang .. ' 阅读集成测试通过')
vim.cmd('qa!')
