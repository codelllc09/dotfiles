-- 在 nvim/ 下执行 nvim --clean -l tests/reading/check.lua，使用已安装的 Python 解析器。
local api, fn = vim.api, vim.fn
local dir = fn.tempname()
fn.mkdir(dir, 'p')
vim.opt.runtimepath:prepend(fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(fn.getcwd() .. '/.config/nvim')
vim.env.XDG_STATE_HOME = dir
vim.g.mapleader = ' '

local function keys(text)
  api.nvim_feedkeys(vim.keycode(text), 'mx', false)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

local function marks()
  return api.nvim_buf_get_extmarks(0, api.nvim_get_namespaces()['reading.notes'], 0, -1, { details = true })
end

local function check()
  assert(vim.startswith(fn.stdpath('state'), dir .. '/'))
  require('reading').setup()
  local file = dir .. '/profile.py'
  fn.writefile(fn.readfile('tests/reading/profile.py'), file)
  vim.cmd.edit(file)
  vim.bo.filetype = 'python'
  vim.treesitter.get_parser(0):parse()
  local sent, reply, cancelled
  local executable = fn.executable
  fn.executable = function(bin) return bin == 'pi' and 1 or executable(bin) end
  vim.system = function(cmd, opts, callback)
    assert(cmd[1] == 'pi' and vim.tbl_contains(cmd, '--no-tools'))
    sent, reply = opts.stdin, callback
    return { is_closing = function() return false end, kill = function() cancelled = true end }
  end
  fn.confirm = function() return 2 end
  keys('6G rt')
  assert(not sent)
  fn.confirm = function() return 1 end
  keys(' rv')
  assert(#vim.json.decode(sent) == 2 and not sent:find('get_cached'))
  reply({ code = 0, stdout = '["未找到时返回 -1。","0 也是有效结果。"]' })
  assert(vim.wait(300, function() return #marks() == 2 end))
  assert(marks()[1][2] == 4 and marks()[2][2] == 6)
  sent = nil
  keys(' rt')
  assert(#marks() == 1)
  keys(' rt')
  assert(not sent and #marks() == 2)
  keys('8G0fglviw rt')
  assert(vim.json.decode(sent)[1] == 'get_cached')
  keys(' rc')
  assert(cancelled)
  reply({ code = 0, stdout = '["迟到的回复"]' })
  keys(' re')
  assert(sent:find('def lookup') and not sent:find('scores'))
  reply({ code = 0, stdout = '只排除 None。' })
  assert(vim.wait(300, function() return #marks() == 1 and marks()[1][4].virt_lines ~= nil end))
  assert(not vim.bo.modified)
  keys(' rc')
  assert(#marks() == 0)

  local label = '主线'
  Snacks = { input = function(_, cb) cb(label) end }
  keys('8G0fgl rm')
  local function items()
    local list = {}
    require('reading.bookmarks').list(function(_, _, opts) list = opts.items end)
    return list
  end
  assert(vim.deep_equal(items()[1].pos, { 8, 13 }))
  api.nvim_buf_set_lines(0, 0, 0, false, { '# extra' })
  assert(items()[1].pos[1] == 9)
  vim.cmd('silent write')
  vim.cmd.bwipeout()
  vim.cmd.edit(file)
  assert(vim.b.reading_marks[1].label == label and items()[1].pos[1] == 9)
  label = '入口'
  keys('9G rm')
  assert(#items() == 1 and items()[1].label == label)
  label = ''
  keys(' rm')
  assert(vim.tbl_isempty(vim.b.reading_marks))
end

local ok, err = xpcall(check, debug.traceback)
fn.delete(dir, 'rf')
assert(ok, err)
print('阅读测试通过')
