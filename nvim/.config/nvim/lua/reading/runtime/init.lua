-- 运行时版本绑定在这一棵树上。只在语言服务指向标准库声明时构建索引。
local M = {}
local api, fn = vim.api, vim.fn
local paths = require('reading.paths')
local worker = require('reading.worker')
local script = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2)) .. '/index.py'
local cache = fn.stdpath('cache') .. '/reading/runtime-1'
-- 只为已下载的 V8 Torque、DynASM 文件补语法，预览和进入文件用同一规则。
vim.filetype.add({ pattern = {
  [vim.pesc(cache) .. '/.+%.tq'] = 'c',
  [vim.pesc(cache) .. '/.+%.dasc'] = 'asm',
} })
local pending = {}
local instances = setmetatable({}, { __mode = 'v' })
local Runtime = {}
Runtime.__index = Runtime

local function run(kind, input, build, done)
  local cmd = worker.command(script, kind)
  if not cmd then return done(nil) end
  if build then cmd[#cmd + 1] = cache end
  local ok = pcall(vim.system, cmd, {
    stdin = vim.json.encode(input), timeout = build and 240000 or 5000,
  }, vim.schedule_wrap(function(result)
    if result.code == 0 then
      local parsed, data = pcall(vim.json.decode, result.stdout)
      if parsed and type(data) == 'table' then return done(data) end
    end
    done(nil)
  end))
  if not ok then done(nil) end
end

function M.detect(buf, client, kind, done)
  local path = paths.normalize(api.nvim_buf_get_name(buf))
  local folders, root = {}, vim.fs.root(path, '.git') or client.root_dir
  for dir in vim.fs.parents(path) do
    if paths.boundary(dir) then break end
    folders[#folders + 1] = dir
    if paths.key(dir) == paths.key(root) then break end
  end
  local opts = { folders = folders, path = path }
  if kind == 'lua' then
    local home = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(script))))
    opts.nvim = (paths.relative(path, home) or paths.relative(path, fn.stdpath('config'))
      or paths.relative(path, fn.stdpath('data') .. '/site') or paths.relative(path, vim.env.VIMRUNTIME)) ~= nil
    opts.setting = vim.tbl_get(client.settings or {}, 'Lua', 'runtime', 'version') or 'LuaJIT'
    opts.embedded, opts.arch = jit.version, jit.arch
  end
  run(kind, opts, false, function(env)
    if not env then return done() end
    local rt = instances[env.key] or setmetatable({
      env = env, kind = kind, root = cache .. '/' .. env.key .. '/', label = env.label,
    }, Runtime)
    instances[env.key] = rt
    done(rt)
  end)
end

function Runtime:read()
  if self.index then return true end
  local file = self.root .. 'index.json'
  if fn.filereadable(file) == 0 then return false end
  local ok, data = pcall(function() return vim.json.decode(table.concat(fn.readfile(file), '\n')) end)
  if ok and type(data) == 'table' and next(data) then self.index = data; return true end
  return false
end

function Runtime:prepare(done)
  if self:read() then return done(true) end
  local key = self.env.key
  if pending[key] then return table.insert(pending[key], done) end
  if fn.isdirectory(self.root) == 1 and not self:read() then
    vim.notify('源碼索引無法讀取，移走此目錄後重試 ' .. self.root, vim.log.levels.WARN)
    return done(false)
  end
  pending[key] = { done }
  vim.api.nvim_echo({ { '正在建立 ' .. self.label .. ' 源碼索引…', 'MoreMsg' } }, false, {})
  run(self.kind, self.env, true, function(result)
    local callbacks = pending[key]
    pending[key] = nil
    local ready = result and result.key == key and self:read()
    if not ready then vim.notify(self.label .. ' 下載、校驗或索引失敗，保留聲明', vim.log.levels.WARN) end
    for _, cb in ipairs(callbacks) do cb(ready) end
  end)
end

-- 同名类方法不是模块函数。只接声明在模块顶层的函数。
local function node_export(file, row, name, files)
  if not files[file] then
    local lines = fn.readfile(file)
    local text = table.concat(lines, '\n')
    local ok, parser = pcall(vim.treesitter.get_string_parser, text, 'typescript')
    if not ok then return end
    files[file] = { root = parser:parse()[1]:root(), lines = lines, text = text }
  end
  local doc = files[file]
  local pos = (doc.lines[row] or ''):find(name, 1, true)
  if not pos then return end
  local node = doc.root:named_descendant_for_range(row - 1, pos - 1, row - 1, pos - 1)
  while node and node:type() ~= 'function_signature' do node = node:parent() end
  if not node or not node:field('name')[1] or vim.treesitter.get_node_text(node:field('name')[1], doc.text) ~= name then return end
  node = node:parent()
  if node:type() == 'export_statement' then node = node:parent() end
  if node:type() ~= 'statement_block' or node:parent():type() ~= 'module' then return end
  local owner = node:parent():field('name')[1]
  local module = owner and vim.treesitter.get_node_text(owner, doc.text):sub(2, -2):gsub('^node:', '')
  if module and file:match('/@types/node/(.+)%.d%.ts$') == module then return 'node:' .. module .. '.' .. name end
end

function M.match(kind, symbol, files)
  if not symbol.uri:match('^file:') then return end
  local file = paths.normalize(vim.uri_to_fname(symbol.uri))
  local row = symbol.selectionRange.start.line + 1
  if kind == 'lua' then
    if not paths.relative(file, fn.stdpath('cache') .. '/lua_ls/meta') or fn.filereadable(file) == 0 then return end
    local name = (fn.readfile(file, '', row)[row] or ''):match('^function%s+([%w_%.:]+)%s*%(')
    if name then return (name:gsub(':', '.')) end
  elseif kind == 'libc' then
    if not file:match('^/usr/include/.*%.h$') or fn.filereadable(file) == 0 then return end
    local header = table.concat(fn.readfile(file, '', 20), '\n')
    if header:find('GNU C Library', 1, true) then return symbol.name end
  elseif kind == 'node' then
    if fn.filereadable(file) == 0 then return end
    files = files or {}
    if file:match('/@types/node/.+%.d%.ts$') then return node_export(file, row, symbol.name, files) end
    if not file:match('/typescript/lib/lib%.es[%w%.]+%.d%.ts$') then return end
    files[file] = files[file] or fn.readfile(file)
    for i = row, 1, -1 do
      local line = files[file][i] or ''
      local owner = line:match('^interface%s+([%w_]+)')
      if owner then
        owner = owner:gsub('Constructor$', ''):gsub('^Readonly', '')
        if owner:match('^[%a]+%d+%a*Array$') then owner = 'TypedArray' end
        return owner .. '.' .. symbol.name
      end
      if line:match('^}') then break end
    end
  end
end

function Runtime:location(key, loc)
  loc = loc or (self.index and self.index[key])
  if not loc and self.kind == 'node' and key:match('^%u+%.') then
    loc = self.index[key:gsub('^(%u)(%u+)%.', function(a, b) return a .. b:lower() .. '.' end)]
  end
  if type(loc) ~= 'table' or type(loc[1]) ~= 'string' or loc[1]:find('..', 1, true) or loc[1]:match('^/')
    or type(loc[2]) ~= 'number' or loc[2] < 1 or type(loc[3]) ~= 'number' or loc[3] < 0
    or type(loc[4]) ~= 'string' or type(loc[5]) ~= 'string' then return end
  local file = self.root .. loc[1]
  if fn.filereadable(file) == 0 then return end
  local line = fn.readfile(file, '', loc[2])[loc[2]]
  if not line or line:sub(loc[3] + 1, loc[3] + #loc[4]) ~= loc[4] then return end
  return { text = key .. ' ' .. loc[4], name = key, file = file, pos = { loc[2], loc[3] },
    end_pos = { loc[2], loc[3] + #loc[4] }, note = loc[5] .. ' · ' .. loc[4], runtime = loc }
end

local function helper(runtime, item, name, buckets)
  local letter = name:sub(1, 1):lower()
  if not letter:match('^[a-z_]$') then return end
  if not buckets[letter] then
    local path = runtime.root .. 'helpers-' .. letter .. '.json'
    local ok, data = pcall(function() return vim.json.decode(table.concat(fn.readfile(path), '\n')) end)
    buckets[letter] = ok and data or {}
  end
  local same, visible = {}, {}
  for _, loc in ipairs(buckets[letter][name] or {}) do
    if loc[1] == item.runtime[1] then same[#same + 1] = loc end
    if not loc[6] and loc[5] ~= 'js' and (loc[5] == 'tq') == vim.endswith(item.file, '.tq') then
      visible[#visible + 1] = loc
    end
  end
  local choices = #same > 0 and same or visible
  if #choices == 1 then return runtime:location(name, choices[1]) end
end

function Runtime:populate(nodes, done)
  local targets, files = {}, {}
  for _, node in ipairs(nodes) do
    node.runtime_key = M.match(self.kind, node.symbol, files)
    if node.runtime_key then
      node.indexing = true
      targets[#targets + 1] = node
    end
  end
  if #targets == 0 then return done(true) end
  self:prepare(function(ok)
    for _, node in ipairs(targets) do
      node.indexing, node.declined = nil, not ok
      if ok then node.native = self:location(node.runtime_key) end
    end
    done(ok)
  end)
end

-- 展开时只解析选中的函数。无法证明具体被调实现时保留精确调用行。
function Runtime:calls(item)
  local file, loc = item.file, item.runtime
  local first = loc[2]
  local calls, buckets = { item }, {}
  if loc[5] == 'DynASM' then return calls end
  local lines = fn.readfile(file, '', first + 1500)
  local lang = loc[5] == 'LUA' and 'lua' or file:match('%.js$') and 'javascript' or 'c'
  local body, opened = {}, false
  for row = first, #lines do
    local line = lines[row]
    if lang == 'lua' then
      if line:match('^%s*%*/') then break end
      body[#body + 1] = row == first and 'return' or line
    else
      if lang == 'javascript' then
        opened = true
      elseif not opened then
        local brace = line:find('{', 1, true)
        if brace then line, opened = string.rep(' ', brace - 1) .. line:sub(brace), true else line = '' end
      end
      if loc[5] == 'C++' or loc[5] == 'cc' then line = line:gsub('::', '__') end
      if loc[5] == 'Torque' or loc[5] == 'tq' then
        line = line:gsub('<[%w_]+>', function(s) return string.rep(' ', #s) end)
      end
      body[#body + 1] = line
      if opened and line:match('^}') then break end
    end
  end
  if lang ~= 'lua' and not opened then return calls end
  local text = (lang == 'c' and 'void body()\n' or '\n') .. table.concat(body, '\n')
  local ts = vim.treesitter
  local root = ts.get_string_parser(text, lang):parse()[1]:root()
  if lang ~= 'lua' and root:named_child(0) then
    local first_node = root:named_child(0)
    root = first_node:field('body')[1] or first_node
  end
  local query = ts.query.parse(lang, lang == 'lua' and '(function_call name: (identifier) @call)'
    or lang == 'javascript' and '(call_expression function: [(identifier) (member_expression property: (property_identifier) @prop)] @call)'
    or '(call_expression function: [(identifier) (field_expression field: (field_identifier) @prop)] @call)')
  for capture, node in query:iter_captures(root, text) do
    local offset, col, _, stop = node:range()
    local row = first + offset - 1
    local name = lines[row] and lines[row]:sub(col + 1, stop)
    if name and node:named_child_count() == 0 and name:match('^[%w_:]+$') then
      local target = lang ~= 'lua' and query.captures[capture] == 'call' and helper(self, item, name, buckets) or nil
      local call = target or { text = name, name = name, file = file, pos = { row, col },
        end_pos = { row, col + #name }, note = '調用處' }
      if target then call.note = '' end
      call.line, call.col, call.code = row, col, lines[row]
      calls[#calls + 1] = call
    end
  end
  return calls
end

return M
