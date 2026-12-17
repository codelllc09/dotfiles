-- 用实际配置启动 runtime/probe.{lua,c,ts}，首次查标准库可能按需下载。
local api, fn = vim.api, vim.fn
local buf = api.nvim_get_current_buf()
local lang = vim.bo.filetype
local sample = ({
  lua = { row = 2, word = 'upper', name = 'string.upper', local_row = 7, local_def = 6 },
  c = { row = 4, word = 'strlen', name = 'strlen' },
  typescript = { row = 2, word = 'toUpperCase', name = 'String.toUpperCase', local_row = 10, local_def = 8 },
})[lang]

local function wait(label, predicate)
  assert(vim.wait(30000, predicate, 40), lang .. ' ' .. label .. fn.execute('messages'):sub(-500))
end

local function press(keys)
  api.nvim_feedkeys(vim.keycode(keys), 'mx', false)
  vim.wait(85)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

local function open(row, word, key, expect)
  api.nvim_win_set_cursor(0, { row, assert(fn.getline(row):find(word, 1, true)) - 1 })
  press(' r' .. key)
  local p
  wait(word, function()
    p = Snacks.picker.get()[1]
    if not p or p:is_active() then return false end
    local root = p:items()[1]
    return root and root.name == expect and root.node.children and not root.node.loading
  end)
  return p
end

local function close(p)
  p:close()
  wait('返回', function() return api.nvim_get_current_buf() == buf end)
end

local function check()
  vim.o.columns, vim.o.lines = 112, 32
  local row, word, name = sample.row, sample.word, sample.name
  if sample.local_row then
    local p = open(sample.local_row, word, 'o', word)
    local root = p:items()[1]
    assert(root.pos[1] == sample.local_def and root.file == api.nvim_buf_get_name(buf))
    assert(p:items()[2].name == 'inspect')
    close(p)
  end
  local p = open(row - 1, 'inspect', 'o', 'inspect')
  local index
  wait('运行时实现', function()
    for i, it in ipairs(p:items()) do
      if it.name == name and it.runtime then index = i; return true end
    end
  end)
  local target = p:items()[index]
  p.list:view(index, 1, true)
  wait('选中', function() return p:current().node == target.node end)
  press('<C-l>')
  wait('子调用', function() return target.node.children and #target.node.children > 0 end)
  assert(p:current().node == target.node)
  press('<Tab>')
  wait('调用点', function() return p:current().site end)
  assert(p:current().file == api.nvim_buf_get_name(buf) and p:current().pos[1] == row)
  close(p)
  p = open(row, word, 'i', name)
  assert(p:items()[1].file == target.file)
  assert(vim.iter(p:items()):any(function(it) return it.name == 'inspect' and it.pos[1] == row end))
  close(p)
  p = open(row, word, 'o', name)
  local origin = p:items()[1]
  assert(origin.file == target.file and #p:items() > 1)
  assert(fn.readfile(origin.file, '', origin.pos[1])[origin.pos[1]]:find(origin.runtime[4], 1, true))
  press('<CR>')
  wait('进入实现', function() return api.nvim_buf_get_name(0) == origin.file end)
  assert(api.nvim_win_get_cursor(0)[1] == origin.pos[1])
  press('<C-o>')
  wait('跳回原文件', function() return api.nvim_get_current_buf() == buf end)
  assert(api.nvim_win_get_cursor(0)[1] == row)
  if lang == 'typescript' then
    p = open(6, 'map', 'o', 'Array.map')
    assert(p:items()[1].runtime and #p:items() > 1)
    close(p)
  end
  print(lang, origin.name, origin.runtime[1], origin.pos[1], '通过')
end

local ok, err = xpcall(check, debug.traceback)
if not ok then print(err); vim.cmd('cquit!') end
vim.cmd('qa!')
