-- Python 的声明身份用于查调用者，C 的源码位置只负责预览、跳转和下游。
local M = {}
local fn, ts = vim.fn, vim.treesitter
local paths = require('reading.paths')

-- 不通过调用者拼写猜类型。只认 typeshed 标准库中的实际声明及它的词法作用域。
function M.resolve(item, stubs)
  if not item or not item.uri:match('^file:') then return end
  local path = paths.normalize(vim.uri_to_fname(item.uri))
  local module = path:match('/typeshed%-fallback/stdlib/(.+)%.pyi$') or path:match('/typeshed/stdlib/(.+)%.pyi$')
  if not module or fn.filereadable(path) == 0 then return end
  module = module:gsub('/__init__$', ''):gsub('/', '.')
  stubs = stubs or {}
  stubs[path] = stubs[path] or fn.readfile(path)
  local row, lines = item.selectionRange.start.line + 1, stubs[path]
  local indent, kind, name = (lines[row] or ''):match('^(%s*)(%a+)%s+([%w_]+)')
  if name ~= item.name or (kind ~= 'class' and kind ~= 'def') then return end
  for i = row - 1, 1, -1 do
    if #indent == 0 then break end
    local space, token, owner = lines[i]:match('^(%s*)(%a+)%s*([%w_]*)')
    if space and #space < #indent then
      if token == 'class' then name = owner .. '.' .. name end
      if token == 'def' then return end
      indent = space
    end
  end
  local key = module .. '.' .. name
  return { key = key, name = module == 'builtins' and name or key, constructor = kind == 'class', module = module }
end

local function implementation(source, entry)
  local lines = fn.readfile(source.root .. entry.file, '', entry.last)
  local first = entry.row
  if entry.col == 0 and first > 1 and lines[first - 1]:match('^[%w_ *]+$') then first = first - 1 end
  local target = entry.macro and entry.macro.argument or entry.impl
  if not lines[entry.last] or (not entry.macro and not lines[entry.last]:match('^}'))
    or (lines[entry.row] or ''):sub(entry.col + 1, entry.col + #target) ~= target then return end
  local code, rows = {}, {}
  for n = first, entry.last do
    if not lines[n]:find('/*[clinic end generated code:', 1, true) then
      code[#code + 1], rows[#rows + 1] = lines[n], n
    end
  end
  if entry.macro then
    code[#code + 1] = ''
    for n = entry.macro.first, entry.macro.last do
      code[#code + 1], rows[#code + 1] = lines[n], n
    end
  end
  return table.concat(code, '\n'), rows, entry.row - first + 1, code, target
end

local function origin(source, symbol, entry)
  return {
    origin = true, name = symbol.name, text = symbol.name .. ' ' .. entry.impl,
    version = source.version, note = (entry.macro and '宏 · ' or '') .. entry.impl,
    file = source.root .. entry.file, pos = { entry.row, entry.col }, entry = entry,
  }
end

-- 组装列表只查索引。被选中或展开后才读取函数片段。
function M.cached(source, symbol)
  local entry = source:lookup(symbol.key, symbol.constructor)
  if entry then return origin(source, symbol, entry) end
end

function M.items(source, symbol, entry, origin_only)
  local ok, text, rows, row, lines, target = pcall(implementation, source, entry)
  if not ok or not text then
    -- 索引已加载但文件可能被移走或截断，后续刷新也要回退到声明。
    entry.unavailable = true
    return {}
  end
  local original = text
  local function preview(r, col, stop)
    return { text = original, ft = 'c', loc = false, extmarks = {
      { row = r, col = col, end_col = stop, hl_group = 'IncSearch', priority = 200 },
    } }
  end
  local items = { origin(source, symbol, entry) }
  items[1].preview = preview(row, entry.col, entry.col + #target)
  if origin_only then return items end
  if entry.macro then
    -- 按原始行列解析宏内的函数体，不把宏调用本身当成下游。
    local body = {}
    for i, line in ipairs(lines) do
      body[i] = rows[i] and rows[i] > entry.macro.first and rows[i] <= entry.macro.last
        and line:gsub('##', '__'):gsub('\\$', '') or ''
    end
    text = table.concat(body, '\n')
  end
  local parser = ts.get_string_parser(text, 'c')
  local root = parser:parse()[1]:root()
  -- 宏还可能生成文档字符串等声明，只取实际函数体中的调用。
  local body = ts.query.parse('c', '(function_definition body: (compound_statement) @body)')
  for _, node in body:iter_captures(root, text) do root = node; break end
  local query = ts.query.parse('c', '(call_expression function: (identifier) @callee)')
  local buckets = {}
  for _, node in query:iter_captures(root, text) do
    local name = ts.get_node_text(node, text)
    if name ~= 'assert' then
      local r, col, _, stop = node:range()
      local line = rows[r + 1]
      local file, pos = source:definition(name, entry.file, buckets)
      local note = not file and '調用處' or ''
      local outer = node:parent():parent()
      if outer:type() == 'argument_list' and ts.get_node_text(outer:parent(), text):match('^assert%(') then
        note = file and '僅斷言' or '僅斷言 · 調用處'
      end
      items[#items + 1] = {
        text = name, name = name, note = note, line = line, col = col, code = lines[r + 1],
        file = file or source.root .. entry.file, pos = pos or { line, col },
        preview = not file and preview(r + 1, col, stop) or nil,
      }
    end
  end
  return items
end

function M.load(source, symbol, done, origin_only)
  source:prepare(function(ready)
    if not ready then return done(nil, true) end
    local entry = source:lookup(symbol.key, symbol.constructor)
    if not entry then return done() end
    local ok, items = pcall(M.items, source, symbol, entry, origin_only)
    if ok and #items > 0 then return done(items) end
    entry.unavailable = true
    vim.notify('無法解析 CPython 源碼，改看類型聲明', vim.log.levels.WARN)
    done()
  end)
end

return M
