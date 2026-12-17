-- 在 nvim/ 下执行 nvim --clean -l tests/reading/check.lua，需要 Python、Lua、TypeScript、C 解析器。
local api, fn = vim.api, vim.fn
local dir = fn.tempname()
fn.mkdir(dir, 'p')
vim.opt.runtimepath:prepend(fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(fn.getcwd() .. '/.config/nvim')
vim.env.XDG_STATE_HOME = dir
vim.env.XDG_CACHE_HOME = dir .. '/cache'
api.nvim_create_autocmd('VimLeave', { once = true, callback = function() fn.delete(dir, 'rf') end })
vim.g.mapleader = ' '

local function keys(text)
  api.nvim_feedkeys(vim.keycode(text), 'mx', false)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

local function marks()
  return api.nvim_buf_get_extmarks(0, api.nvim_get_namespaces()['reading.notes'], 0, -1, { details = true })
end

local function check_builtin_calls()
  local cp = require('reading.cpython')
  local source = require('reading.cpython.source')
  local function write(file, lines)
    fn.mkdir(vim.fs.dirname(file), 'p')
    assert(fn.writefile(lines, file) == 0)
    return vim.uri_from_fname(file)
  end
  local stub = write(dir .. '/typeshed-fallback/stdlib/builtins.pyi', {
    'class bytearray:', '    def append(self, x): ...',
    'class list(Sequence):', '    def append(self, x): ...', 'def len(x): ...',
  })
  local function resolve(name, row, uri)
    return cp.resolve({ name = name, uri = uri or stub, selectionRange = { start = { line = row - 1 } } })
  end
  assert(not resolve('append', 2))
  assert(not resolve('len', 1, write(dir .. '/example.py', { 'def len(x): return 0' })))
  assert(resolve('append', 4).name == 'list.append')
  local entry = resolve('len', 5)
  assert(entry.impl == 'builtin_len')
  local ready
  fn.confirm = function() return 2 end
  source.prepare(function(ok) ready = ok end)
  assert(ready == false)

  -- 特意用小型替身验证调用是从语法树提取的，不能把注释和字符串算进去。
  write(source.root .. entry.file, {
    'int', 'builtin_len(void)', '/*[clinic end generated code: test]*/', '{',
    '    /* ignore_me(); */', '    const char *s = "fake()";',
    '    assert(check());', '    return outer(inner());', '}',
  })
  local calls = cp.items(entry)
  local origin = table.remove(calls, 1)
  assert(origin.origin and origin.name == 'len' and origin.file == source.root .. entry.file)
  assert(origin.pos[1] == 2 and origin.preview.extmarks[1].row == 2)
  local format = require('reading.outgoing').format
  assert(format(origin)[1][1]:find('定义') and format(origin)[3][1] == 'bltinmodule.c:2')
  assert(format(calls[1])[1][1]:find('↳'))
  local stub_item = { name = 'len', file = 'builtins.pyi', pos = { 5, 0 }, origin = true }
  assert(format(stub_item)[1][1]:find('声明'))
  assert(#calls == 3 and calls[1].name == 'check' and calls[1].note == '仅断言')
  assert(calls[2].name == 'outer' and calls[3].name == 'inner' and calls[3].line == 8)
  local preview = calls[3].preview
  local mark = preview.extmarks[1]
  local line = vim.split(preview.text, '\n')[mark.row]
  assert(line:sub(mark.col + 1, mark.end_col) == 'inner')
end

local function check_positions()
  local refs = require('reading.references')
  assert(refs.category('/repo/lib.py', '/repo') == '项目')
  assert(refs.category('/repo/sub/tests/lib.py', '/repo') == '测试')
  assert(refs.category('/repo/src/app.spec.ts', '/repo') == '测试')
  assert(refs.category('/repo-other/lib.py', '/repo') == '外部')
  local file = dir .. '/calls.py'
  fn.writefile({ '名字 = len(a) - len(b)' }, file)
  local function range(col)
    return { start = { line = 0, character = col }, ['end'] = { line = 0, character = col + 3 } }
  end
  local n = { client = { offset_encoding = 'utf-16' }, site_uri = vim.uri_from_fname(file),
    sites = { range(5), range(14) } }
  local tree = require('reading.outgoing')
  local rows = tree.locations(n)
  assert(#rows == 2 and rows[1].pos[2] == 9 and rows[2].pos[2] == 18)
  assert(tree.format(rows[2])[2][1]:find('calls.py:1:15') and tree.format(rows[2])[4][1] == 'len')
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, fn.readfile(file))
  local win = api.nvim_open_win(buf, false, {
    relative = 'editor', row = 0, col = 0, width = 40, height = 1,
  })
  local keep = fn.matchaddpos('IncSearch', { { 1, 1, 3 } }, 10, -1, { window = win })
  local highlights = require('reading.highlights')
  highlights.render(win, {
    { range = range(5), kind = 3 }, { range = range(14), kind = 2 },
  }, 'utf-16')
  local positions = {}
  for _, match in ipairs(fn.getmatches(win)) do positions[match.group] = match.pos1 end
  assert(vim.deep_equal(positions.ReadingWrite, { 1, 10, 3 }))
  assert(vim.deep_equal(positions.ReadingRead, { 1, 19, 3 }))
  assert(#fn.getmatches() == 0)
  highlights.setup()
  api.nvim_exec_autocmds('WinLeave', {})
  assert(#fn.getmatches(win) == 1 and fn.getmatches(win)[1].id == keep)
  api.nvim_win_close(win, true)
  api.nvim_buf_delete(buf, { force = true })
end

local function check()
  assert(vim.startswith(fn.stdpath('state'), dir .. '/'))
  assert(vim.startswith(fn.stdpath('cache'), dir .. '/'))
  check_builtin_calls()
  assert(loadfile('tests/reading/graph.lua'))(dir)
  check_positions()
  vim.o.lines = 20 -- 本屏只包含 lookup 的文档字符串和注释块
  require('reading').setup()
  assert(fn.maparg(' rd', 'n', false, true).desc == '值到哪去')
  assert(fn.maparg(' ru', 'n', false, true).desc == '值从哪来')
  assert(fn.maparg(' ro', 'n', false, true).desc == '它调用谁')
  local file = dir .. '/profile.py'
  fn.writefile(fn.readfile('tests/reading/profile.py'), file)
  vim.cmd.edit(file)
  vim.bo.filetype = 'python'
  vim.treesitter.get_parser(0):parse()
  local sent, prompt, reply, cancelled
  local executable = fn.executable
  fn.executable = function(bin) return bin == 'pi' and 1 or executable(bin) end
  vim.system = function(cmd, opts, callback)
    assert(cmd[1] == 'pi' and vim.tbl_contains(cmd, '--no-tools'))
    sent, prompt, reply = opts.stdin, cmd[#cmd], callback
    return { is_closing = function() return false end, kill = function() cancelled = true end }
  end
  fn.confirm = function() return 2 end
  keys('6G rt')
  assert(not sent)
  fn.confirm = function() return 1 end
  keys(' rv')
  assert(vim.deep_equal(vim.json.decode(sent), {
    'Return a cached score, or -1 on a miss.',
    'A cached zero is a valid result.\nOnly None means that the key was not found.',
  }), sent)
  reply({ code = 0, stdout = '["“”“未找到时返回 -1。”“”","0 也是“有效”结果。"]' })
  assert(vim.wait(300, function() return #marks() == 2 end))
  assert(marks()[1][2] == 4 and marks()[2][2] == 6)
  local function translation(mark)
    local chunks = mark[4].virt_lines[1]
    assert(chunks[2][1] == '▎ ' and chunks[3][2] == 'ReadingTranslation')
    return vim.trim(chunks[3][1])
  end
  assert(translation(marks()[1]) == '未找到时返回 -1。')
  assert(translation(marks()[2]) == '0 也是“有效”结果。')
  assert(api.nvim_get_hl(0, { name = 'ReadingTranslation' }).bg)
  assert(fn.getline(5):find('"""', 1, true))
  sent = nil
  keys(' rt')
  assert(#marks() == 1)
  keys(' rt')
  assert(not sent and #marks() == 2)
  local function reload()
    keys(' rc')
    package.loaded['reading.notes'] = nil
    package.loaded['reading.cache'] = nil
    sent = nil
    fn.confirm = function() error('缓存命中时不应请求授权') end
  end
  reload()
  keys('5G rt')
  keys(' rv')
  assert(not sent and #marks() == 2 and translation(marks()[2]) == '0 也是“有效”结果。')
  local root = fn.stdpath('cache') .. '/reading/v1/'
  local function files() return fn.glob(root .. '*/*.json', false, true) end
  assert(#files() == 2 and fn.getfperm(files()[1]) == 'rw-------')
  for _, path in ipairs(files()) do
    local raw = table.concat(fn.readfile(path))
    assert(vim.json.decode(raw).translation and not raw:find('cached'))
  end

  -- 在跨行注释的第一行重做，原结果保留到新版通过校验。
  fn.confirm = function() return 1 end
  keys('6G rr')
  local redo = vim.json.decode(sent)
  assert(redo.source:find('A cached zero') and redo.previous == '0 也是“有效”结果。')
  assert(prompt:find('别扭') and prompt:find('误译'))
  assert(#marks() == 3 and translation(marks()[3]) == redo.previous)
  local notify, warning = vim.notify
  vim.notify = function(msg) warning = msg end
  reply({ code = 0, stdout = '[]' })
  assert(vim.wait(300, function() return #marks() == 2 end))
  vim.notify = notify
  assert(warning:find('格式') and translation(marks()[2]) == redo.previous)
  reload()
  keys('6G rt')
  assert(translation(marks()[1]) == redo.previous)
  fn.confirm = function() return 1 end
  keys(' rr')
  reply({ code = 0, stdout = '["缓存值为 0 也算命中。"]' })
  assert(vim.wait(300, function() return #marks() == 1 end))
  assert(translation(marks()[1]) == '缓存值为 0 也算命中。')
  reload()
  keys(' rv')
  assert(not sent and translation(marks()[2]) == '缓存值为 0 也算命中。')
  fn.confirm = function() return 1 end
  keys('8G0fglviw rt')
  assert(vim.json.decode(sent)[1] == 'get_cached')
  keys(' rc')
  assert(cancelled)
  reply({ code = 0, stdout = '["迟到的回复"]' })
  keys(' re')
  assert(sent:find('def lookup') and not sent:find('scores'))
  reply({ code = 0, stdout = '只排除 None。' })
  assert(vim.wait(300, function() return #marks() == 1 and marks()[1][4].virt_lines ~= nil end))
  keys(' rr')
  redo = vim.json.decode(sent)
  assert(redo.source:find('def lookup') and redo.previous == '只排除 None。')
  assert(prompt:find('不对') and prompt:find('不够清楚'))
  reply({ code = 0, stdout = '只有 None 才触发回退，0 会原样返回。' })
  assert(vim.wait(300, function() return #marks() == 1 end))
  assert(marks()[1][4].virt_lines[1][2][1]:find('原样返回'))
  assert(#files() == 2) -- 解释不写入磁盘
  assert(not vim.bo.modified)
  keys(' rc')
  assert(#marks() == 0)

  assert(vim.wo.winbar:find('ReadingScope'))
  keys('58Gzt')
  api.nvim_exec_autocmds('CursorMoved', { buffer = 0 })
  local function header()
    return api.nvim_eval_statusline(vim.wo.winbar, { use_winbar = true, highlights = true })
  end
  local bar = header()
  assert(fn.line('w0') > 23 and bar.str:find('class Leaderboard') and bar.str:find('def report'))
  local groups = {}
  for _, match in ipairs(bar.highlights) do
    groups[match.groups[#match.groups]] = bar.str:sub(match.start + 1)
  end
  assert(groups.ReadingScopeType:find('^Leaderboard') and groups.ReadingScopeFunction:find('^report'))
  vim.cmd('rightbelow 36vsplit')
  vim.cmd('wincmd p')
  api.nvim_exec_autocmds('WinResized', {})
  assert(vim.trim(header().str) == 'Leaderboard  ›  report', header().str)
  vim.cmd.only()
  keys(' rh')
  api.nvim_exec_autocmds('WinEnter', {})
  assert(vim.wo.winbar == '')
  keys(' rh')
  assert(header().str:find('report'))
  vim.cmd('new ' .. dir .. '/notes.md')
  assert(vim.bo.filetype == 'markdown')
  assert(vim.wo.winbar == '')
  vim.cmd.enew()
  vim.wo[0][0].winbar = '自定义标题'
  vim.bo.filetype = 'python'
  assert(vim.wo.winbar == '自定义标题')
  vim.cmd.close()
  assert(header().str:find('report'))

  local label = '主线'
  Snacks = { input = function(_, cb) cb(label) end }
  keys('8G0fgl rm')
  local function items()
    local list = {}
    require('reading.bookmarks').list(function(_, _, opts) list = opts.finder() end)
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

  label = '[主线] 入口'
  keys('24G rm')
  label = '[主线] 缓存'
  keys('9G rm')
  label = '单独看'
  keys('6G rm')
  require('reading.bookmarks').list(function(_, _, opts)
    local p = { find = function() end }
    local first = opts.finder()[1]
    assert(first.label == '入口' and first.route == '主线')
    opts.actions.route(p)
    assert(#opts.finder() == 2)
    opts.actions.move_down(p, first)
    assert(opts.finder()[1].label == '缓存' and first.seq == 2)
  end)
  vim.cmd('silent write')
  vim.cmd.bwipeout()
  vim.cmd.edit(file)
  assert(#items() == 3 and items()[1].label == '缓存' and items()[3].route == '默认')

  api.nvim_buf_set_lines(0, 0, -1, false, { "r'''Keep \"quoted\" text.", "Second line.'''", '"""See above."""' })
  vim.treesitter.get_parser(0):parse()
  keys('gg rt')
  assert(vim.json.decode(sent)[1] == 'Keep "quoted" text.\nSecond line.', sent)
  keys(' rc')
  keys('3GV rt')
  assert(vim.json.decode(sent)[1] == 'See above.', sent)
  reply({ code = 0, stdout = vim.json.encode({ "'''参见上文。'''" }) })
  assert(vim.wait(300, function() return marks()[1] and marks()[1][4].virt_lines ~= nil end))
  assert(translation(marks()[1]) == '参见上文。')

  -- 命中、缺失和同屏重复同时出现，只发一条新的注释。
  keys(' rc')
  api.nvim_buf_set_lines(0, 0, -1, false, { '# See above.', '', '# Another entry.', '', '# Another entry.' })
  vim.treesitter.get_parser(0):parse()
  keys('gg rv')
  assert(translation(marks()[1]) == '参见上文。')
  assert(vim.deep_equal(vim.json.decode(sent), { 'Another entry.' }), sent)
  reply({ code = 0, stdout = '["另一项。"]' })
  assert(vim.wait(300, function() return #marks() == 3 end))
  assert(translation(marks()[2]) == '另一项。' and translation(marks()[3]) == '另一项。')
  keys(' rc')
  local _, paragraphs = require('reading.docs').parse({
    '```python', 'def read(key):', '```', 'See above.', '', '~~~', '>>> read(key)', '~~~',
    '    read(key)', 'Return a value.', '',
  })
  assert(vim.deep_equal(paragraphs, { 'See above.', 'Return a value.' }))
  local docs
  require('reading.notes').translate_docs(api.nvim_get_current_buf(), paragraphs, function(result) docs = result end)
  assert(docs['See above.'] == '参见上文。')
  assert(vim.deep_equal(vim.json.decode(sent), { 'Return a value.' }))
  reply({ code = 0, stdout = '["返回一个值。"]' })
  assert(vim.wait(300, function() return docs['Return a value.'] == '返回一个值。' end))
  sent = nil
  require('reading.notes').translate_docs(api.nvim_get_current_buf(), paragraphs, function(result)
    assert(result['Return a value.'] == '返回一个值。')
  end)
  assert(not sent and #marks() == 0)
  local key = fn.sha256('tAnother entry.')
  fn.writefile({ '{' }, root .. key:sub(1, 2) .. '/' .. key .. '.json')
  sent = nil
  keys('3G rt')
  assert(vim.json.decode(sent)[1] == 'Another entry.')
  keys(' rc')
end

check()
print('阅读测试通过')
