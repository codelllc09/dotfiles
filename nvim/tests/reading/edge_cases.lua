-- 在 nvim/ 下用 nvim --clean -l tests/reading/edge_cases.lua。
-- 需要 Python、Lua 解析器和 Pyright。Snacks 安装在别处时指定 SNACKS_RTP。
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

local function keys(seq)
  api.nvim_feedkeys(vim.keycode(seq), 'mx', false)
  vim.wait(65)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

local function comments()
  vim.cmd.enew()
  vim.bo.filetype = 'python'
  api.nvim_buf_set_lines(0, 0, -1, false, {
    '# Module note', 'def run():', '    # Function note', '    r"""First line.', '    Last line."""',
    '    x = "not documentation"', '    "another expression"',
    'def dynamic(x):', '    f"Run {x}"', 'def binary():', '    b"binary payload"',
    'def pair():', '    "first", "second"', 'def singleton():', '    "tuple",',
    'class Reader:', '    "Class notes"', '    async def load(self):', '        u"Async notes"',
  })
  local original, executable, confirm = vim.system, fn.executable, fn.confirm
  local sent
  fn.confirm = function() return 1 end
  fn.executable = function(bin) return bin == 'pi' and 1 or executable(bin) end
  vim.system = function(cmd, opts)
    assert(cmd[1] == 'pi')
    sent = vim.json.decode(opts.stdin)
    return { is_closing = function() return true end }
  end
  local function expect(seq, texts)
    sent = nil
    keys(seq)
    keys(' rc')
    assert(vim.deep_equal(sent, texts), vim.inspect(sent))
  end
  local ok, err = pcall(function()
    -- 语法包自己的高亮往往只有 @string，没有 @string.documentation。
    vim.treesitter.query.set('python', 'highlights', '(comment) @comment (string) @string')
    expect('gg rv', { 'Module note', 'Function note', 'First line.\n    Last line.', 'Class notes', 'Async notes' })
    vim.treesitter.query.set('python', 'highlights', '')
    expect('3G rt', { 'Function note' })
    local body = string.rep('More details.\n', 65)
    api.nvim_buf_set_lines(0, 0, -1, false, vim.split('"""' .. body .. 'End."""', '\n'))
    expect('gg rt', { body .. 'End.' })
    expect('G rt', { body .. 'End.' })
    expect('gg rv', nil) -- 整屏翻译仍只取完整片段
  end)
  vim.system, fn.executable, fn.confirm = original, executable, confirm
  vim.cmd.bwipeout({ bang = true })
  assert(ok, err)
end

local function callbacks()
  local file = dir .. '/callbacks.lua'
  fn.writefile({
    'local function ping() end',
    'local hooks = { stop = function() ping(); ping() end }',
    'register(function() ping() end)',
    'local function caller() ping() end',
    'local dynamic = { [key] = function() ping() end }',
  }, file)
  local calls = require('reading.runtime.lua_calls')
  local uri = vim.uri_from_fname(file)
  local client = { offset_encoding = 'utf-8' }
  function client:request(method, _, reply)
    assert(method == 'textDocument/references')
    local refs = {}
    for i, line in ipairs(fn.readfile(file)) do
      if i > 1 then
        for col in line:gmatch('()ping') do
          refs[#refs + 1] = { uri = uri, range = { start = { line = i - 1, character = col - 1 } } }
        end
      end
    end
    reply(nil, refs)
    return true
  end
  local symbol = { uri = uri, selectionRange = { start = { line = 0, character = 15 } } }
  local function incoming(item)
    local edges
    calls.query(client, 0, item, true, function(_, result) edges = result end)
    return require('reading.outgoing').children({ client = client, depth = 0, symbol = item }, edges, true)
  end
  local rows = incoming(symbol)
  assert(#rows == 4 and #rows[1].sites == 2, '同一回调内的调用点应合并')
  assert(rows[1].symbol.name == 'stop' and rows[3].symbol.name == 'caller')
  for _, i in ipairs({ 2, 4 }) do
    assert(rows[i].symbol.name:find('匿名') and #incoming(rows[i].symbol) == 0, rows[i].symbol.name)
  end
end

local function navigation()
  local src, dst = dir .. '/caller.py', dir .. '/target.py'
  fn.writefile({ 'def leaf(x): return x', 'def wrap(x): return leaf(x)' }, dst)
  fn.writefile({
    'from target import wrap', 'def entry(x): return wrap(x)',
    'from typing import overload', 'class One:',
    '    @overload', '    def send(self, x: int) -> int: ...',
    '    @overload', '    def send(self, x: str) -> str: ...',
    '    def send(self, x): return x', 'class Two:', '    def send(self, x): return x',
    'def invoke(z: One | Two):', '    return z.send(1)',
  }, src)
  vim.cmd.edit(fn.fnameescape(dst))
  local other = api.nvim_get_current_win()
  vim.cmd.vsplit(fn.fnameescape(src))
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local id = assert(vim.lsp.start({ name = 'pyright', root_dir = dir, cmd = { 'pyright-langserver', '--stdio' } }))
  local client = assert(vim.lsp.get_client_by_id(id))
  assert(vim.wait(12000, function() return client.initialized end))
  keys('2G04l ro')
  local p
  assert(vim.wait(12000, function()
    p = Snacks.picker.get()[1]
    return p and not p:is_active() and #p:items() == 2
  end), '打开调用树')
  p.input:set('wrap')
  p:find()
  assert(vim.wait(2000, function() return #p:items() == 1 and p:current().name == 'wrap' end))
  -- 无头模式手动触发清空搜索时的 TextChangedI，并让回复晚于列表刷新。
  local request, release = client.request
  function client:request(method, params, done, ...)
    if method ~= 'callHierarchy/outgoingCalls' then return request(self, method, params, done, ...) end
    return request(self, method, params, function(err, result)
      release = function() done(err, result) end
    end, ...)
  end
  p:action('expand_call')
  api.nvim_exec_autocmds('TextChangedI', { buffer = p.input.win.buf })
  assert(vim.wait(5000, function() return release and #p:items() == 2 and not p:is_active() end))
  release()
  assert(vim.wait(5000, function() return #p:items() == 3 and not p:is_active() end), '展开搜索结果')
  vim.wait(150)
  assert(p:current().name == 'wrap', '清空搜索后焦点应留在展开的节点')
  client.request = request
  p.list:view(3, 1, true)
  p:action('expand_call')
  assert(vim.wait(3000, function() return p:current() and p:current().node.children ~= nil end))
  p.input:set('leaf')
  p:find()
  assert(vim.wait(2000, function() return #p:items() == 1 and p:current().name == 'leaf' end))
  p:action('expand_call')
  api.nvim_exec_autocmds('TextChangedI', { buffer = p.input.win.buf })
  vim.wait(150)
  assert(p:current().name == 'leaf', '已查询的叶节点不应跳回根节点')
  p.list:view(2, 1, true)
  p:action('confirm')
  assert(vim.wait(2000, function() return fn.expand('%:p') == dst and fn.line('.') == 2 end))
  keys('<C-o>')
  local back = api.nvim_get_current_win() == win and api.nvim_get_current_buf() == buf
    and fn.line('.') == 2 and fn.col('.') == 5 and api.nvim_win_get_cursor(other)[1] == 1
  assert(back, 'Ctrl+o 应回到原窗口的原始位置')

  -- 一个调用点对应多个重载和两个类。下游保留所有位置，查方法本身时按实现去重。
  keys('12G04l ro')
  assert(vim.wait(5000, function()
    p = Snacks.picker.get()[1]
    return p and #p:items() == 5 and not p:is_active()
  end))
  local names = {}
  for _, item in ipairs(p:items()) do
    names[item.pos[1]] = item.name
    if not item.origin then assert(item.node.candidate and #item.node.sites == 1) end
  end
  p:close()
  vim.wait(100)
  for _, key in ipairs({ ' ro', ' ri' }) do
    keys('13G0fs' .. key)
    assert(vim.wait(5000, function()
      p = Snacks.picker.get()[1]
      return p and p:current() and not p:is_active()
    end))
    local items = p:items()
    assert(#items == 2 and items[1].name == 'One.send' and items[1].pos[1] == 9
      and items[2].name == 'Two.send' and items[2].pos[1] == 11, p.title)
    p:close()
    vim.wait(100)
  end
  client:stop(true)
  assert(vim.wait(3000, function() return not vim.lsp.get_client_by_id(id) end), '等待 Pyright 退出')
  assert(names[6] == 'One.send' and names[8] == 'One.send' and names[9] == 'One.send'
    and names[11] == 'Two.send', vim.inspect(names))
end

local function late_docs()
  local docs, notes = require('reading.docs'), require('reading.notes')
  local pending, cancelled, calls = {}, {}, 0
  local client = { offset_encoding = 'utf-16' }
  function client:request(_, _, cb)
    pending[#pending + 1] = cb
    return true, #pending
  end
  function client:cancel_request(id) cancelled[id] = true end
  local translate = notes.translate_docs
  notes.translate_docs = function(_, _, _, cached) if not cached then calls = calls + 1 end end
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local count = #api.nvim_list_wins()
  local function open(pin) docs.open(buf, client, function() return true end, pin) end
  local function reply(i) pending[i](nil, { contents = { kind = 'markdown', value = 'Read the response.' } }) end
  open(true)
  open(false)
  assert(docs.close_panel())
  reply(1)
  notes.translate_docs = translate
  assert(api.nvim_get_current_win() == win and #api.nvim_list_wins() == count and calls == 0, '关闭后不应重开文档或翻译')
  assert(cancelled[1], '关闭后应取消待处理的手动文档')
  notes.translate_docs = function() calls = calls + 1 end
  open(true)
  open(false)
  open(false)
  reply(2)
  assert(calls == 0, '旧答复不得触发翻译')
  reply(3)
  notes.translate_docs = translate
  assert(docs.close_panel())
  assert(cancelled[2] and not cancelled[3] and calls == 1, '只接受最后一次请求')
end

local function bookmarks()
  if #api.nvim_tabpage_list_wins(0) == 1 then vim.cmd.vsplit() end
  vim.cmd('wincmd =') -- 单独运行也要覆盖左右分屏均分后的书签重绘
  local file = dir .. '/end.txt'
  fn.writefile({ 'start', 'middle', 'end' }, file)
  vim.cmd.edit(fn.fnameescape(file))
  local input = Snacks.input
  Snacks.input = function(_, cb) cb('[測試] 末尾') end
  local marks = require('reading.bookmarks')
  api.nvim_win_set_cursor(0, { 3, 1 })
  marks.edit()
  Snacks.input = input
  local function expect(row)
    keys(' rb')
    local p = assert(Snacks.picker.get()[1])
    assert(vim.wait(1500, function() return p:current() and not p:is_active() end))
    local item = p:current()
    local pos = item.pos
    p:close()
    vim.wait(80)
    assert(item.label == '末尾' and pos[1] == row, vim.inspect(pos))
  end
  keys('dd')
  expect(2)
  keys('u')
  expect(3)
  vim.cmd.bwipeout({ bang = true })
  fn.writefile({ 'start' }, file)
  vim.cmd.edit(fn.fnameescape(dir .. '/other.txt'))
  expect(1)
  vim.cmd.edit(fn.fnameescape(file))
  expect(1)
  local both = dir .. '/both.txt'
  fn.writefile({ 'a', 'b', 'c' }, both)
  vim.cmd.edit(fn.fnameescape(both))
  local default
  Snacks.input = function(opts, cb) default = opts.default; cb(fn.getline('.')) end
  for _, row in ipairs({ 2, 3 }) do
    api.nvim_win_set_cursor(0, { row, 0 })
    marks.edit()
  end
  keys('dd')
  marks.edit()
  Snacks.input = input
  assert(default == 'b', '不能误改原在第 3 行的书签')
  vim.cmd.write()
  vim.cmd.bwipeout()
  vim.cmd.edit(fn.fnameescape(both))
  api.nvim_win_set_cursor(0, { 2, 0 })
  local select, choices = vim.ui.select
  vim.ui.select = function(items, _, cb)
    choices = #items
    for _, m in ipairs(items) do if m.label == 'c' then return cb(m) end end
  end
  Snacks.input = function(opts, cb) default = opts.default; cb('') end
  marks.edit()
  vim.ui.select, Snacks.input = select, input
  assert(choices == 2 and default == 'c' and #vim.b.reading_marks == 1 and vim.b.reading_marks[1].label == 'b')
  vim.cmd.bwipeout({ bang = true })
end

local function unsaved_marks()
  local file = dir .. '/steps.txt'
  fn.writefile({ 'first', 'call()', 'gap', 'call()', 'end' }, file)
  vim.cmd.edit(fn.fnameescape(file))
  local marks = require('reading.bookmarks')
  local function mark(row, label)
    api.nvim_win_set_cursor(0, { row, 2 })
    local input = Snacks.input
    Snacks.input = function(_, done) done(label) end
    marks.edit()
    Snacks.input = input
  end
  local function expect(a, b, c)
    local positions = {}
    marks.list(function(_, _, opts)
      for _, item in ipairs(opts.finder()) do
        if item.file == file then positions[item.label] = item.pos end
      end
    end)
    assert(vim.deep_equal(positions, { renamed = { a, 2 }, last = { b, 2 }, gap = c and { c, 2 } }),
      vim.inspect(positions))
  end
  mark(2, 'first')
  api.nvim_buf_set_lines(0, 0, 0, false, { 'insert' })
  mark(5, 'last')
  mark(3, 'renamed')
  expect(3, 5)
  vim.cmd('edit!')
  expect(2, 4) -- 放弃插行后两个同文调用仍应各归其位
  api.nvim_buf_set_lines(0, 0, 1, false, {})
  mark(2, 'gap')
  expect(1, 3, 2)
  vim.cmd('edit!')
  expect(2, 4, 3)
  api.nvim_buf_set_lines(0, 0, 0, false, { 'insert' })
  vim.cmd.write()
  vim.cmd('edit!')
  expect(3, 5, 4)
end

local function history()
  local file = dir .. '/trace.txt'
  fn.writefile({ 'start', 'target', 'other' }, file)
  vim.cmd.edit(fn.fnameescape(file))
  local buf = api.nvim_get_current_buf()
  api.nvim_win_set_cursor(0, { 2, 1 })
  api.nvim_exec_autocmds('CursorHold', { buffer = buf })
  api.nvim_buf_set_lines(buf, 0, 0, false, { '插入🔭' })
  local function expect(row)
    local found = {}
    require('reading.history').list(function(_, _, opts)
      for _, item in ipairs(opts.items) do
        if item.file == file and item.time then found[#found + 1] = item.pos end
      end
    end)
    assert(vim.deep_equal(found, { { row, 1 } }), vim.inspect(found))
  end
  expect(3)
  api.nvim_exec_autocmds('CursorHold', { buffer = buf })
  api.nvim_buf_set_lines(buf, 0, 1, false, {})
  expect(2)
  vim.cmd.bwipeout({ bang = true })
  vim.cmd.edit(fn.fnameescape(file))
  api.nvim_buf_set_lines(0, 0, 0, false, { 'again' })
  expect(3)
  vim.cmd.bwipeout({ bang = true })
end

local failures = {}
for _, test in ipairs({ comments, callbacks, navigation, late_docs, bookmarks, unsaved_marks, history }) do
  local ok, err = xpcall(test, debug.traceback)
  if not ok then failures[#failures + 1] = err end
end
assert(#failures == 0, table.concat(failures, '\n'))
print('译注、Lua 回调、导航、文档、书签与历史测试通过')
