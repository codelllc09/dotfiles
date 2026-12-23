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

local function check_runtime_declarations()
  local runtime = require('reading.runtime')
  local folder = dir .. '/node_modules/@types/node'
  fn.mkdir(folder, 'p')
  local file = folder .. '/tools.d.ts'
  assert(fn.writefile({
    'declare module "node:tools" {',
    '  export class Gadget { spin(): void }',
    '  export function spin(): void',
    '  namespace Inner { function spin(): void }',
    '}',
  }, file) == 0)
  local files = {}
  local function match(row)
    return runtime.match('node', {
      uri = vim.uri_from_fname(file), name = 'spin', selectionRange = { start = { line = row - 1 } },
    }, files)
  end
  assert(not match(2) and not match(4))
  assert(match(3) == 'node:tools.spin')
  file = dir .. '/tools.d.ts'
  assert(fn.writefile({ 'export function spin(): void' }, file) == 0)
  assert(not match(1))
end

local function check_builtin_calls()
  local cp = require('reading.cpython')
  local sources = require('reading.cpython.source')
  local source = sources.for_version('3.10.9')
  local other = sources.for_version('3.10.10')
  assert(source == sources.for_version('3.10.9') and source.root ~= other.root)
  assert(not sources.for_version('3.10') and not sources.for_version('3.10.9/..'))
  assert(sources.for_version('3.19.0rc1'))
  local function write(file, lines)
    fn.mkdir(vim.fs.dirname(file), 'p')
    assert(fn.writefile(lines, file) == 0)
    return vim.uri_from_fname(file)
  end
  local stub = write(dir .. '/typeshed-fallback/stdlib/builtins.pyi', {
    'class bytearray:', '    def append(self, x): ...',
    'class list(Sequence):', '    def append(self, x): ...', 'def len(x): ...',
    'class set(MutableSet):', '    def add(self, x): ...',
    'class dict(Mapping):', '    def get(self, key): ...', '    def add(self, x): ...',
  })
  local function resolve(name, row, uri)
    return cp.resolve({ name = name, uri = uri or stub, selectionRange = { start = { line = row - 1 } } })
  end
  assert(resolve('append', 2).key == 'builtins.bytearray.append')
  assert(not resolve('len', 1, write(dir .. '/example.py', { 'def len(x): return 0' })))
  assert(resolve('append', 4).name == 'list.append')
  assert(resolve('add', 7).name == 'set.add' and resolve('get', 9).name == 'dict.get')
  assert(not resolve('add', 9))
  assert(not resolve('add', 2, write(dir .. '/builtins.pyi', { 'class set:', '    def add(self): ...' })))
  local symbol = resolve('len', 5)
  -- 模拟下载进程，确认只构建请求的版本，并发查询和缓存命中都不会重复下载。
  local system, finish = vim.system, nil
  local requests, ready = 0, 0
  vim.system = function(argv, _, callback)
    requests, finish = requests + 1, callback
    assert(argv[#argv] == source.version and argv[#argv - 2]:match('index%.py$'))
  end
  local function loaded(ok) assert(ok); ready = ready + 1 end
  source:prepare(loaded)
  source:prepare(loaded)
  assert(requests == 1 and ready == 0 and not other:ready())

  -- 特意用小型替身验证调用是从语法树提取的，不能把注释和字符串算进去。
  local entry = { file = 'Python/bltinmodule.c', impl = 'builtin_len', row = 2, col = 0, last = 9 }
  local short = { file = 'Modules/sample.c', impl = 'sample_emit_impl', row = 3, col = 0, last = 6 }
  write(source.root .. 'exports.json', { vim.json.encode({ [symbol.key] = entry, emit = short }) })
  write(source.root .. short.file, {
    '#define MODULE_NAME "_sample"', 'static int', 'sample_emit_impl(void)', '{', '  return 0;', '}',
    'static PyMethodDef methods[] = { SAMPLE_EMIT_METHODDEF };',
    'static struct PyModuleDef mod = { PyModuleDef_HEAD_INIT, MODULE_NAME, NULL, 0, methods, NULL };',
    'static struct PyModuleDef other = { PyModuleDef_HEAD_INIT, "other", NULL, 0, other_methods, NULL };',
  })
  write(source.root .. entry.file, {
    'int', 'builtin_len(void)', '/*[clinic end generated code: test]*/', '{',
    '    /* ignore_me(); */', '    const char *s = "fake()";',
    '    assert(check());', '    return outer(inner());', '}',
  })
  finish({ code = 0 })
  assert(vim.wait(500, function() return ready == 2 end))
  source:prepare(loaded)
  vim.system = system
  assert(requests == 1 and ready == 3)
  assert(not cp.cached(source, resolve('add', 10)))
  assert(cp.cached(source, symbol).pos[1] == 2)
  assert(not cp.cached(other, symbol))
  assert(source:lookup('_sample.emit').impl == short.impl)
  assert(not source:lookup('other.emit') and not source:lookup('builtins.emit'))
  local calls = cp.items(source, symbol, entry)
  local origin = table.remove(calls, 1)
  assert(origin.origin and origin.name == 'len' and origin.file == source.root .. entry.file)
  assert(origin.pos[1] == 2 and origin.preview.extmarks[1].row == 2)
  local format = require('reading.outgoing').format
  assert(format(origin)[1][1]:find('定義') and format(origin)[3][1] == 'bltinmodule.c:2')
  assert(format(calls[1])[1][1]:find('↳'))
  local stub_item = { name = 'len', file = 'builtins.pyi', pos = { 5, 0 }, origin = true }
  assert(format(stub_item)[1][1]:find('聲明'))
  assert(#calls == 3 and calls[1].name == 'check' and calls[1].note == '僅斷言 · 調用處')
  assert(calls[2].name == 'outer' and calls[3].name == 'inner' and calls[3].line == 8)
  local preview = calls[3].preview
  local mark = preview.extmarks[1]
  local line = vim.split(preview.text, '\n')[mark.row]
  assert(line:sub(mark.col + 1, mark.end_col) == 'inner')
  write(source.root .. entry.file, { 'int', 'builtin_len(void)' })
  assert(#cp.items(source, symbol, source:lookup(symbol.key)) == 0)
  assert(not cp.cached(source, symbol))
end

-- 模拟 Pyright 对同名方法别名返回两个类。必须在各自的赋值行上查右值。
local function check_aliases()
  local file = dir .. '/methods.py'
  local uri = vim.uri_from_fname(file)
  fn.writefile({
    'class A:', '    def send(self): pass', '    emit = send',
    'class B:', '    def send(self): pass', '    emit = send',
  }, file)
  local function range(row, col)
    return { start = { line = row, character = col }, ['end'] = { line = row, character = col + 4 } }
  end
  local client = { offset_encoding = 'utf-16' }
  function client:request(method, params, reply)
    if method == 'textDocument/definition' then
      reply(nil, { { uri = uri, range = range(2, 4) }, { uri = uri, range = range(5, 4) } })
    else
      assert(method == 'textDocument/prepareCallHierarchy')
      assert(params.textDocument.uri == uri and params.position.character == 11)
      local row = params.position.line - 1
      reply(nil, { { uri = uri, name = 'send', kind = 6, selectionRange = range(row, 8) } })
    end
    return true
  end
  local function resolve()
    local result
    require('reading.python_calls').recover(0, client, 'emit', function() return true end, function(items, paths)
      for i, item in ipairs(items) do
        local path = paths[i]
        assert(#path == 1 and path[1].text == 'emit = send' and path[1].uri == uri)
        assert(path[1].range.start.line == item.selectionRange.start.line + 1)
      end
      result = vim.tbl_map(function(item) return item.selectionRange.start.line end, items)
    end)
    return result
  end
  assert(vim.deep_equal(resolve(), { 1, 4 }))
  -- 第二个结果无实现时，不能默默选中第一个。
  fn.writefile({ 'class A:', '    def send(self): pass', '    emit = send', '', 'class B:', '    emit = factory()' }, file)
  assert(#resolve() == 0)

  -- 连续别名保留中间位置，回到同一个赋值位置时立即终止。
  local function chain(cycle)
    fn.writefile({ 'emit = copy', 'copy = ' .. (cycle and 'emit' or 'send'), 'def send(): pass' }, file)
    local queries, result = 0
    function client:request(method, params, reply)
      queries = queries + 1
      if method == 'textDocument/definition' then
        local row = queries == 3 and 1 or 0
        reply(nil, { uri = uri, range = range(row, 0) })
      elseif params.position.line == 1 and not cycle then
        reply(nil, { { uri = uri, name = 'send', kind = 12, selectionRange = range(2, 4) } })
      else
        reply(nil, {})
      end
      return true
    end
    require('reading.python_calls').recover(0, client, 'emit', function() return true end, function(items, paths)
      result = items
      if not cycle then
        assert(#paths[1] == 2 and paths[1][1].text == 'emit = copy' and paths[1][2].text == 'copy = send')
      end
    end)
    assert(queries == (cycle and 5 or 4))
    return result
  end
  assert(chain(false)[1].name == 'send' and #chain(true) == 0)
end

local function check_positions()
  local refs = require('reading.references')
  assert(refs.category('/repo/lib.py', '/repo') == '項目')
  assert(refs.category('/repo/sub/tests/lib.py', '/repo') == '測試')
  assert(refs.category('/repo/src/app.spec.ts', '/repo') == '測試')
  assert(refs.category('/repo-other/lib.py', '/repo') == '外部')
  local paths = require('reading.paths')
  if fn.has('win32') == 1 then
    assert(refs.category([[c:\项目\Tests\lib.py]], 'C:/项目') == '測試')
    assert(refs.category([[C:\项目二\lib.py]], 'c:/项目') == '外部')
    assert(paths.key([[D:\Été\file.ts]]) == paths.key('d:/été/FILE.ts'))
    assert(paths.normalize([[d:\$HOME\lib.ts]]) == 'D:/$HOME/lib.ts')
    assert(paths.boundary('C:/') and paths.boundary([[\\host\share]]) and paths.boundary(vim.env.TEMP))
    assert(not paths.boundary([[C:\项目]]))
  else
    assert(refs.category('/Repo/app.py', '/repo') == '外部')
    assert(refs.category([[/repo/sub\tests\lib.py]], '/repo') == '項目')
    assert(paths.normalize([[/repo/$HOME\file]]) == [[/repo/$HOME\file]])
  end
  local file = dir .. '/calls.py'
  fn.writefile({ '名字 = len(a) - len(b)' }, file)
  local function range(col)
    return { start = { line = 0, character = col }, ['end'] = { line = 0, character = col + 3 } }
  end
  local n = { client = { offset_encoding = 'utf-16' }, site_uri = vim.uri_from_fname(file),
    sites = { range(5), range(14) } }
  local tree = require('reading.outgoing')
  -- 重导出曾把另一份文件的第 31 列套在仅 9 字符的第 3 行。
  local alias = dir .. '/alias.py'
  fn.writefile({ 'from shared import emit as emit', 'def emit(x): pass', '---------', 'async def 发送(): pass' }, alias)
  local function definition(row, col, len, name)
    return require('reading.python_calls').definition(vim.uri_from_fname(alias), {
      start = { line = row - 1, character = col }, ['end'] = { line = row - 1, character = col + len },
    }, name or 'emit', 'utf-16', true)
  end
  assert(not definition(3, 30, 4) and not definition(3, 8, 4) and not definition(10, 0, 4))
  assert(not definition(1, 27, 4) and not definition(2, 4, 4, 'miss'))
  assert(definition(2, 4, 4) and definition(4, 10, 2, '发送'))
  local editing = fn.bufadd(alias)
  fn.bufload(editing)
  api.nvim_buf_set_lines(editing, 1, 2, false, { 'x' })
  assert(not definition(2, 4, 4))
  api.nvim_buf_set_lines(editing, 0, -1, false, {
    '    emit = send  # alias', '发送 = 消息.send', 'emit = make()', 'emit = make().send', 'emit = a if flag else b',
  })
  local kind, target = definition(1, 4, 4)
  assert(not kind and target.name == 'send' and target.character == 11)
  local _, member = definition(2, 0, 2, '发送')
  assert(member.name == 'send' and member.character == 8)
  for i = 3, 5 do assert(not select(2, definition(i, 0, 4))) end
  api.nvim_buf_delete(editing, { force = true })
  local target = { uri = n.site_uri, selectionRange = range(5) }
  local parent = { client = n.client, depth = 0, symbol = target }
  for _, incoming in ipairs({ true, false }) do
    local edge = { to = target, from = target, fromRanges = { range(5), range(5), range(14) } }
    local children = tree.children(parent, { edge, edge }, incoming)
    assert(#children == 1 and #children[1].sites == 2)
  end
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

local function check_windows_venv()
  if fn.has('win32') == 0 then return end
  -- 通过真实的 stdin 管道传入非 ASCII 路径。空启动器只能靠读取元数据识别。
  local root = dir .. '/中文 项目🔭'
  local exe = root .. '/.venv/Scripts/python.exe'
  fn.mkdir(vim.fs.dirname(exe), 'p')
  fn.writefile({}, exe)
  fn.writefile({ 'implementation = CPython', 'version_info = 3.13.3' }, root .. '/.venv/pyvenv.cfg')
  local buf = api.nvim_create_buf(false, false)
  api.nvim_buf_set_name(buf, root .. '/main.py')
  local client = { root_dir = root, settings = { python = { pythonPath = exe } } }
  local version, path
  require('reading.cpython.source').for_buffer(buf, client, function(source, interpreter)
    version, path = source and source.version or false, interpreter
  end)
  assert(vim.wait(5000, function() return version ~= nil end))
  assert(version == '3.13.3' and vim.fs.normalize(path) == exe, vim.inspect({ version, path }))
  api.nvim_buf_delete(buf, { force = true })
end

local function check()
  assert(vim.startswith(fn.stdpath('state'), dir .. '/'))
  assert(vim.startswith(fn.stdpath('cache'), dir .. '/'))
  check_builtin_calls()
  check_windows_venv()
  check_runtime_declarations()
  assert(loadfile('tests/reading/graph.lua'))(dir)
  check_aliases()
  check_positions()
  vim.o.lines = 20 -- 本屏只包含 lookup 的文档字符串和注释块
  require('reading').setup()
  assert(fn.maparg(' rd', 'n', false, true).desc == '值到哪去')
  assert(fn.maparg(' ru', 'n', false, true).desc == '值從哪來')
  assert(fn.maparg(' ro', 'n', false, true).desc == '它調用誰')
  local file = dir .. '/profile.py'
  fn.writefile(fn.readfile('tests/reading/profile.py'), file)
  vim.cmd.edit(fn.fnameescape(file))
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
  assert(prompt:find('繁体中文'))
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
  assert(#files() == 2)
  if fn.has('win32') == 0 then assert(fn.getfperm(files()[1]) == 'rw-------') end
  for _, path in ipairs(files()) do
    local raw = table.concat(fn.readfile(path))
    assert(vim.json.decode(raw).translation and not raw:find('cached'))
  end

  -- 在跨行注释的第一行重做，原结果保留到新版通过校验。
  fn.confirm = function() return 1 end
  keys('6G rr')
  local redo = vim.json.decode(sent)
  assert(redo.source:find('A cached zero') and redo.previous == '0 也是“有效”结果。')
  assert(prompt:find('别扭') and prompt:find('误译') and prompt:find('繁体中文'))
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
  assert(prompt:find('summary') and prompt:find('steps'))
  reply({ code = 0, stdout = '只排除 None。' })
  assert(vim.wait(300, function() return #marks() == 1 and marks()[1][4].virt_lines ~= nil end))
  keys(' rr')
  redo = vim.json.decode(sent)
  assert(redo.source:find('def lookup') and redo.previous == '只排除 None。')
  assert(prompt:find('不对') and prompt:find('不够清楚') and prompt:find('steps'))
  assert(prompt:find('繁体中文'))
  reply({ code = 0, stdout = '只有 None 才触发回退，0 会原样返回。' })
  assert(vim.wait(300, function() return #marks() == 1 end))
  local function rendered()
    local lines = marks()[1][4].virt_lines
    return vim.tbl_map(function(line)
      return table.concat(vim.tbl_map(function(part) return part[1] end, line))
    end, lines)
  end
  assert(rendered()[1]:find('原样返回'))
  keys(' rc')

  -- 原地解释按块着色，窄屏重排只用内存中的结果，重做失败保留原版。
  local explanation = {
    summary = '按分数生成排行榜。',
    steps = {
      { title = '排名', detail = '同分玩家并列，下一个名次按位置计算。' },
      { title = '截取榜单', detail = '遇到 `rank > limit` 时停止。' },
    },
    note = '分数为 `-1` 的玩家列入 `missing`。',
    example = '第 2 名并列时，前两名可以包含三人。',
  }
  keys('19G0fL re')
  assert(sent:find('class Leaderboard') and sent:find('def report'))
  reply({ code = 0, stdout = '```json\n' .. vim.json.encode(explanation) .. '\n```' })
  assert(vim.wait(300, function() return marks()[1][4].virt_lines ~= nil end))
  local wide = rendered()
  assert(#wide == 5 and wide[1]:find('概覽') and wide[2]:find('01') and wide[3]:find('02'))
  assert(wide[4]:find('注意') and wide[5]:find('示例') and not table.concat(wide):find('`'))
  local function code_highlighted()
    for _, line in ipairs(marks()[1][4].virt_lines) do
      for _, chunk in ipairs(line) do
        if chunk[1] == 'rank > limit' and chunk[2] == 'ReadingExplainCode' then return true end
      end
    end
  end
  assert(code_highlighted())
  sent = nil
  vim.cmd('rightbelow 32vsplit')
  api.nvim_exec_autocmds('WinResized', {})
  assert(vim.wait(300, function() return #rendered() > #wide end))
  assert(code_highlighted())
  for _, line in ipairs(rendered()) do assert(fn.strwidth(line) <= 32, line) end
  vim.cmd.only()
  api.nvim_exec_autocmds('WinResized', {})
  assert(vim.wait(300, function() return vim.deep_equal(rendered(), wide) end))
  keys(' re')
  assert(#marks() == 0)
  keys(' re')
  assert(not sent and vim.deep_equal(rendered(), wide))
  keys(' rr')
  assert(vim.deep_equal(vim.json.decode(sent).previous, explanation))
  warning, vim.notify = nil, function(msg) warning = msg end
  reply({ code = 0, stdout = '{"summary":"损坏的回复"' })
  assert(vim.wait(300, function() return warning ~= nil end))
  vim.notify = notify
  assert(warning:find('格式') and vim.deep_equal(rendered(), wide))
  keys(' rc')
  keys('58GVj re')
  assert(sent:find('rank > limit') and sent:find('break') and not sent:find('def report'))
  reply({ code = 0, stdout = '{"summary":"一旦超过名次上限就退出循环。"}' })
  assert(vim.wait(300, function() return marks()[1][4].virt_lines ~= nil end))
  assert(#rendered() == 1 and rendered()[1]:find('退出循环'))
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
  vim.cmd.new(fn.fnameescape(dir .. '/notes.md'))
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
  vim.cmd.edit(fn.fnameescape(file))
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
    assert(opts.format(opts.finder()[3])[1][1] == '默認  ')
    local first = opts.finder()[1]
    assert(first.label == '入口' and first.route == '主线')
    opts.actions.route(p)
    assert(#opts.finder() == 2)
    opts.actions.move_down(p, first)
    assert(opts.finder()[1].label == '缓存' and first.seq == 2)
  end)
  vim.cmd('silent write')
  vim.cmd.bwipeout()
  vim.cmd.edit(fn.fnameescape(file))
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
