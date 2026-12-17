-- 本机已经建好索引后，nvim --clean -l tests/reading/cpython.lua 3.15.2，不下载。
vim.opt.runtimepath:prepend(vim.fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(vim.fn.getcwd() .. '/.config/nvim')
local source = require('reading.cpython.source').for_version(assert(arg[1], '请指定缓存的 CPython 版本，例如 3.15.2'))
local cp = require('reading.cpython')
assert(source:ready(), '缺少参考源码索引')
local index = vim.json.decode(table.concat(vim.fn.readfile(source.root .. 'exports.json'), '\n'))
local files = {}
for key, entry in pairs(index) do
  files[entry.file] = files[entry.file] or {}
  table.insert(files[entry.file], { key, entry })
end
for file, exports in pairs(files) do
  local lines = vim.fn.readfile(source.root .. file)
  for _, pair in ipairs(exports) do
    local key, e = unpack(pair)
    local name = e.macro and e.macro.argument or e.impl
    assert(lines[e.row]:sub(e.col + 1, e.col + #name) == name, key)
    assert(lines[e.last] and (e.macro or lines[e.last]:match('^}')), key)
  end
end

local function calls(key, constructor)
  local entry = assert(source:lookup(key, constructor), key)
  local items = cp.items(source, { key = key, name = key }, entry)
  assert(items[1].origin and items[1].note:find(entry.impl, 1, true))
  local result = {}
  for i = 2, #items do result[items[i].name] = items[i] end
  return result
end

assert(calls('builtins.set.add').set_add_key.file:match('setobject%.c$'))
local get = calls('builtins.dict.get')
assert(get._Py_dict_lookup or get._Py_dict_lookup_threadsafe or get.PyObject_Hash)
local list = calls('builtins.list.append')
assert(list._PyList_AppendTakeRef or list.app1)
local append = calls('builtins.bytearray.append')
assert(append.PyByteArray_Resize or append.bytearray_resize_lock_held)
assert(calls('builtins.len').PyObject_Size)
assert(calls('builtins.str.upper').case_operation)
assert(calls('builtins.dict.update').dict_update_common)
assert(calls('builtins.all').iternext.note == '調用處')
local range = calls('builtins.range', true)
assert(range.range_from_array or range.PyNumber_Index)
assert(calls('builtins.sorted').PySequence_List)
assert(calls('builtins.zip', true).PyObject_GetIter)
local sqrt = calls('math.sqrt')
assert(sqrt.math_1 and not sqrt.PyDoc_STRVAR)
print(('已核对 %d 条源码坐标，12 组调用检查通过'):format(vim.tbl_count(index)))
