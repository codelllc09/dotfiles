-- 在 nvim/ 下用 nvim --clean -l tests/reading/clang_locations.lua。
-- 需要支持 outgoingCalls 和 symbolInfo 的 clangd、C 解析器与 Snacks。
local api, fn = vim.api, vim.fn
-- tempname() 位于 Nvim 自有临时目录，退出时由 Nvim 在 LSP 写完日志后清理。
local dir = fn.tempname() .. ' 閱讀🔭'
fn.mkdir(dir, 'p')
vim.env.XDG_CACHE_HOME, vim.env.XDG_STATE_HOME = dir .. '/cache', dir .. '/state'
vim.opt.runtimepath:prepend(fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(vim.env.SNACKS_RTP or fn.stdpath('data') .. '/site/pack/core/opt/snacks.nvim')
vim.opt.runtimepath:prepend(fn.getcwd() .. '/.config/nvim')
vim.g.mapleader = ' '
-- -l 下改行列数不会同步扩大屏幕网格，分屏重绘可能越界。
assert(#api.nvim__inspect_cell(1, vim.o.lines - 1, vim.o.columns - 1) > 0, '测试网格未覆盖设置的行列')
require('snacks')
require('reading').setup()
-- 仅验证项目内位置，不依赖本机 libc 的源码索引。
require('reading.runtime').detect = function(_, _, _, done) done() end

local function keys(seq)
  api.nvim_feedkeys(vim.keycode(seq), 'mx', false)
  vim.wait(65)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

local function clang_locations()
  local path = dir .. '/main.c'
  fn.writefile({
    'int resolve(int x);', 'int deferred(int x);', 'static inline int add(int x) { return x + 1; }',
    '#define APPLY(x) resolve(x)',
  }, dir .. '/lib.h')
  fn.writefile({
    '#include "lib.h"', 'int run(int x) { return resolve(x); }',
    'int resolve(int x) { return x ? add(x) : deferred(x); }', 'int macro(int x) { return APPLY(x); }',
    'int wrap(int);', '#define wrap(x) (wrap)(x)', 'int use(int x) { return wrap(x); }',
  }, path)
  vim.cmd.edit(fn.fnameescape(path))
  local id = assert(vim.lsp.start({
    name = 'clangd', root_dir = dir, cmd = { 'clangd', '-j=1', '--background-index=0' },
  }))
  local client = assert(vim.lsp.get_client_by_id(id))
  assert(vim.wait(10000, function() return client.initialized end))
  -- 模拟 clangd 冷启动时先给本文件内的部分结果，后续仍使用真实服务。
  local request, calls = client.request, 0
  function client:request(method, params, cb, ...)
    if method == 'callHierarchy/outgoingCalls' then
      calls = calls + 1
      if calls == 2 then return false end -- 首次复查失败，不应把部分回复永久缓存
      if calls == 1 then
        return request(self, method, params, function(err, result)
          cb(err, { result[1] })
        end, ...)
      end
    end
    return request(self, method, params, cb, ...)
  end
  local function check(row, word, expected, prefix, key, count)
    local col = assert(fn.getline(row):find(word, 1, true)) - 1
    api.nvim_win_set_cursor(0, { row, col })
    keys(key)
    local picker
    assert(vim.wait(5000, function()
      picker = Snacks.picker.get()[1]
      return picker and not picker:is_active() and picker:current() and #picker:items() >= count
        and not picker:current().node.loading
    end))
    local item = picker:current()
    assert(not item.node.error, word)
    local label = require('reading.outgoing').format(item)[1][1]
    local title = picker.title
    local target = fn.fnamemodify(item.file, ':t') .. ':' .. item.pos[1]
    local names = vim.tbl_map(function(i) return i.name end, picker:items())
    picker:close()
    vim.wait(100)
    assert(title:find(word, 1, true), title)
    assert(target == expected and vim.startswith(label, prefix), target .. ' ' .. label)
    return names
  end
  local ok, err = pcall(function()
    check(2, 'resolve', 'main.c:3', '定義', ' ro', 2)
    assert(calls == 2, calls)
    check(2, 'resolve', 'main.c:3', '定義', ' ro', 3)
    local warm = calls
    check(2, 'resolve', 'main.c:3', '定義', ' ro', 3)
    assert(calls == warm, '索引预热后的同一棵树应复用')
    check(4, 'APPLY', 'main.c:3', '定義', ' ro', 3)
    check(2, 'resolve', 'main.c:3', '定義', ' ri', 2)
    check(3, 'deferred', 'lib.h:2', '聲明', ' ro', 1)
    local src = api.nvim_get_current_buf()
    local other = dir .. '/other.c'
    fn.writefile({ '#include "lib.h"', 'int deferred(int x) { return add(x); }', 'int second(int x) { return resolve(x); }' }, other)
    vim.cmd.edit(fn.fnameescape(other))
    assert(vim.lsp.buf_attach_client(0, id))
    api.nvim_win_set_cursor(0, { 2, 4 })
    assert(client:request_sync('textDocument/prepareCallHierarchy',
      vim.lsp.util.make_position_params(0, client.offset_encoding), 5000, 0).result[1])
    vim.cmd.buffer(src)
    local callers = check(2, 'resolve', 'main.c:3', '定義', ' ri', 2)
    assert(vim.tbl_contains(callers, 'second'), vim.inspect(callers))
    check(3, 'deferred', 'other.c:2', '定義', ' ro', 2)
    check(3, 'add', 'lib.h:3', '定義', ' ro', 1)
    check(7, 'wrap', 'main.c:5', '聲明', ' ro', 1)
  end)
  client:stop()
  local stopped = vim.wait(3000, function() return not vim.lsp.get_client_by_id(id) end)
  assert(ok, err)
  assert(stopped, '等待 clangd 退出')
end

local ok, err = xpcall(clang_locations, debug.traceback)
assert(ok, err)
print('clangd 声明、定义、内联与宏调用测试通过')
