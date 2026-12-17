-- 仅在 Pyright 解析到标准库声明时衔接 CPython 的 C 实现。
local M = {}
local fn, ts = vim.fn, vim.treesitter
local source = require('reading.cpython.source')
local entries = {
  append = { name = 'list.append', impl = 'list_append_impl', file = 'Objects/listobject.c' },
  len = { name = 'len', impl = 'builtin_len', file = 'Python/bltinmodule.c' },
}

function M.resolve(item)
  if not item or not entries[item.name] or not item.uri:match('/typeshed%-fallback/stdlib/builtins%.pyi$') then return end
  local path = vim.uri_to_fname(item.uri)
  if fn.filereadable(path) == 0 then return end
  local row = item.selectionRange.start.line + 1
  local lines = fn.readfile(path, '', row)
  local line = lines[row] or ''
  if item.name == 'len' and line:match('^def len%(') then return entries.len end
  -- bytearray 也有 append，不能只看方法名。
  if item.name == 'append' and line:match('^%s+def append%(') then
    for i = row - 1, 1, -1 do
      if lines[i]:match('^class ') then
        if lines[i]:match('^class list%(') then return entries.append end
        return
      end
    end
  end
end

-- 跳转目标按符号查找，不依赖某一版的行号。Py_NewRef 是内联函数的宏别名。
local definitions = {
  _PyList_AppendTakeRef = 'Include/internal/pycore_list.h',
  Py_NewRef = 'Include/refcount.h',
  PyObject_Size = 'Objects/abstract.c',
  PyErr_Occurred = 'Python/errors.c',
  PyLong_FromSsize_t = 'Objects/longobject.c',
}

local function definition(name)
  if not definitions[name] then return end
  local file = source.root .. definitions[name]
  local target = name == 'Py_NewRef' and '_Py_NewRef' or name
  for row, line in ipairs(fn.readfile(file)) do
    local col = line:find('^' .. target .. '%(')
    if not col and line:match('^static inline ') then col = line:find(target .. '%(') end
    if col then return file, { row, col - 1 } end
  end
end

local function implementation(entry)
  local lines = fn.readfile(source.root .. entry.file)
  local first
  for i, line in ipairs(lines) do
    if line:find('^' .. entry.impl .. '%(') then first = i - 1 end
    if first and line == '}' then
      -- 省略 Argument Clinic 生成的校验注释，保留每一行的真实源码位置。
      local code, rows = {}, {}
      for n = first, i do
        if not lines[n]:find('/*[clinic end generated code:', 1, true) then
          code[#code + 1], rows[#rows + 1] = lines[n], n
        end
      end
      return table.concat(code, '\n'), rows, first + 1
    end
  end
end

-- 只解析当前函数，保留嵌套调用，排除注释和字符串。列表预览调用处，回车进入定义。
function M.items(entry)
  local text, rows, definition_line = implementation(entry)
  if not text then return {} end
  local parser = ts.get_string_parser(text, 'c')
  local root = parser:parse()[1]:root()
  local query = ts.query.parse('c', '(call_expression function: (identifier) @callee)')
  local function preview(row, col, stop)
    return { text = text, ft = 'c', loc = false, extmarks = {
      { row = row, col = col, end_col = stop, hl_group = 'IncSearch', priority = 200 },
    } }
  end
  local items = { {
    origin = true, name = entry.name, text = entry.name .. ' ' .. entry.impl, note = entry.impl,
    file = source.root .. entry.file, pos = { definition_line, 0 }, preview = preview(2, 0, #entry.impl),
  } }
  for _, node in query:iter_captures(root, text) do
    local name = ts.get_node_text(node, text)
    if name ~= 'assert' then
      local row, col, _, stop = node:range()
      local line = rows[row + 1]
      local file, pos = definition(name)
      local note = not file and '调用处' or name == 'Py_NewRef' and '宏' or ''
      local outer = node:parent():parent()
      if outer:type() == 'argument_list' and ts.get_node_text(outer:parent(), text):match('^assert%(') then
        note = '仅断言'
      end
      items[#items + 1] = {
        text = name, name = name, note = note, line = line, col = col, code = vim.split(text, '\n')[row + 1],
        file = file or source.root .. entry.file, pos = pos or { line, col },
        preview = preview(row + 1, col, stop),
      }
    end
  end
  return items
end

function M.load(entry, done)
  source.prepare(function(ready)
    if not ready then return done() end
    local ok, items = pcall(M.items, entry)
    if ok and #items > 0 then return done(items) end
    vim.notify('无法解析 CPython 源码，改看类型声明', vim.log.levels.WARN)
    done()
  end)
end

return M
