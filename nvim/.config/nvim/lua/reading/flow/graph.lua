-- 有界、静态的 def-use 图。每次赋值产生一个新值；边记录赋值、实参和返回位置。
local M = {}
local ts = vim.treesitter
local paths = require('reading.paths')

local function field(node, key)
  return node and node:field(key)[1]
end

local function children(node)
  local out = {}
  if node then
    for child in node:iter_children() do
      if child:named() and child:type() ~= 'comment' then out[#out + 1] = child end
    end
  end
  return out
end

local function text(ctx, node)
  return node and ts.get_node_text(node, ctx.file.source) or ''
end

local function vertex(ctx, node, kind, name, len)
  local file = ctx.file
  local row, col = node:start()
  local last, stop = node:end_()
  if #file.nodes >= 8000 then error('當前文件數據流節點過多，請在較小的文件上使用', 0) end
  local line = file.lines[row + 1] or ''
  if last ~= row then stop = #line end
  local v = {
    file = file.path, pos = { row + 1, col }, end_pos = { row + 1, len and col + len or stop },
    line = line, kind = kind, name = (name or text(ctx, node)):gsub('%s+', ' '), scope = ctx.func and ctx.func.name,
    up = {}, down = {}, budget = file.budget,
  }
  file.nodes[#file.nodes + 1] = v
  return v
end

local function edge(a, b, why, call, direction)
  if not a or not b or a == b then return end
  a.budget.left = a.budget.left - 1
  if a.budget.left < 0 then error('數據流分支過多，已停止分析', 0) end
  a.down[#a.down + 1] = { to = b, why = why, call = call, direction = direction }
  b.up[#b.up + 1] = { to = a, why = why, call = call, direction = direction }
end

local function connect(from, to, why, call, direction)
  for _, v in ipairs(from or {}) do edge(v, to, why, call, direction) end
end

local function scope(parent, func)
  return {
    file = parent.file, parent = parent, env = vim.tbl_extend('force', {}, parent.env),
    locals = {}, functions = {}, func = func or parent.func,
  }
end

local function propagate(parent, inner)
  for name, defs in pairs(inner.env) do
    if not inner.locals[name] then parent.env[name] = defs end
  end
end

local function merge(env, other)
  for name, defs in pairs(other) do
    if env[name] ~= defs then
      local joined, seen = {}, {}
      for _, list in ipairs({ env[name] or {}, defs }) do
        for _, v in ipairs(list) do
          if not seen[v] then seen[v] = true; joined[#joined + 1] = v end
        end
      end
      env[name] = joined
    end
  end
end

local funcs = { function_definition = true, function_declaration = true, method_definition = true,
  arrow_function = true, function_expression = true }
local calls = { call = true, function_call = true, call_expression = true, new_expression = true }
local assignments = { assignment = true, augmented_assignment = true, assignment_statement = true,
  variable_declarator = true, init_declarator = true, assignment_expression = true,
  augmented_assignment_expression = true, update_expression = true }
local members = { attribute = true, member_expression = true, field_expression = true,
  dot_index_expression = true, method_index_expression = true }
local constants = { integer = true, float = true, number = true, number_literal = true, string = true,
  string_literal = true, char_literal = true, ['true'] = true, ['false'] = true, none = true,
  ['nil'] = true, null = true, ['table_constructor'] = true, dictionary = true, list = true, array = true, object = true }
local blocks = { module = true, chunk = true, program = true, translation_unit = true, compound_statement = true,
  statement_block = true, block = true, class_body = true }
local ignore = { comment = true, type_annotation = true, type = true, import_statement = true,
  import_from_statement = true, preproc_include = true, function_declarator = true, type_identifier = true,
  interface_declaration = true, type_alias_declaration = true, property_identifier = true, string_content = true }
local walk

local function operands(ctx, node)
  local out = {}
  for _, child in ipairs(children(node)) do vim.list_extend(out, walk(ctx, child)) end
  return out
end

local function declarator(n)
  while field(n, 'declarator') do n = field(n, 'declarator') end
  return n
end

local function define(ctx, node, declared)
  local decl = field(node, 'declarator')
  local id = declared or field(node, 'name') or declarator(decl)
  local name = text(ctx, id)
  local fn = { name = name, params = {}, by_name = {}, returns = {} }
  if id then
    fn.head = vertex(ctx, id, '函數')
  end
  local body = field(node, 'body')
  local inner = scope(ctx, fn)
  local params = field(node, 'parameters') or field(decl, 'parameters')
  local args = params and children(params) or { field(node, 'parameter') }
  for _, param in ipairs(args) do
    local p = field(param, 'name') or field(param, 'pattern') or declarator(field(param, 'declarator'))
    if not p then p = param:type() == 'identifier' and param or param:named_child(0) end
    if p and p:type() == 'identifier' then
      local v = vertex(inner, p, '形參')
      fn.params[#fn.params + 1], fn.by_name[v.name] = v, v
      inner.env[v.name] = { v }
      if field(param, 'value') then connect(walk(ctx, field(param, 'value')), v, '默認值') end
    end
  end
  if id then
    -- Python 实例形参也可能叫 this，按声明绑定，不硬编码 self。
    fn.bound = ctx.class and ctx.file.lang == 'python' and fn.params[1] ~= nil
    local prefix = ctx.class and (fn.bound and fn.params[1].name or 'this') .. '.' or ''
    ctx.functions[prefix .. name] = fn
  end
  if body and not blocks[body:type()] then
    fn.returns = walk(inner, body)
  else
    walk(inner, body)
  end
  if fn.head then
    for _, v in ipairs(fn.returns) do
      table.insert(fn.head.up, { to = v, why = '函數結果' })
    end
  end
  return {}
end

local indices = { subscript = 'subscript', subscript_expression = 'index', bracket_index_expression = 'field' }

local function write(ctx, target, from, local_var, compound, slot)
  if not target then return {} end
  local name = text(ctx, target)
  local v = vertex(ctx, target, '寫入')
  local index = indices[target:type()]
  if index then
    -- 下标自身是读取；数组元素改变后，整个容器的后续使用也可能受影响。
    local owner = target:named_child(0)
    local base = text(ctx, owner)
    connect(walk(ctx, owner), v, '容器原值')
    for _, key in ipairs(target:field(index)) do connect(walk(ctx, key), v, '索引') end
    connect(from, v, '寫入元素')
    ctx.env[base] = { v }
    return { v }
  end
  if compound then connect(ctx.env[name], v, '舊值') end
  connect(from, v, slot and ('返回項 ' .. slot .. '·候選') or '賦值')
  ctx.env[name] = { v }
  if local_var then ctx.locals[name] = true end
  return { v }
end

local function assignment(ctx, node)
  local k = node:type()
  if k == 'assignment_statement' then
    local parts, values = children(node), {}
    local expressions = children(parts[2])
    for i, value in ipairs(expressions) do
      local target = parts[1]:named_child(i - 1)
      if value:type() == 'function_definition' and target then
        define(ctx, value, target)
      else
        values[i] = walk(ctx, value)
        local mod = text(ctx, value):match([=[^require%s*%(?%s*['"]([%w_%.%/]+)['"]]=])
        if mod and target then ctx.file.modules[text(ctx, target)] = mod:gsub('%.', '/') end
      end
    end
    for i, target in ipairs(children(parts[1])) do
      local last = #expressions
      local slot = i > last and last > 0 and calls[expressions[last]:type()] and i - last + 1
      local from = slot and values[last] or values[i]
      if from then write(ctx, target, from, node:parent():type() == 'variable_declaration', false, slot) end
    end
    return {}
  end
  local lhs = field(node, 'left') or field(node, 'name') or declarator(field(node, 'declarator')) or field(node, 'argument')
  local rhs = field(node, 'right') or field(node, 'value')
  if not lhs then return {} end
  if rhs and funcs[rhs:type()] then return define(ctx, rhs, lhs) end
  local local_var = k == 'init_declarator' or k == 'variable_declarator'
  local compound = k == 'update_expression' or k:match('^augmented') or
    (k == 'assignment_expression' and field(node, 'operator') and text(ctx, field(node, 'operator')) ~= '=')
  if lhs:type() == 'pattern_list' or lhs:type() == 'tuple_pattern' then
    local values, split = {}, rhs and (rhs:type() == 'expression_list' or rhs:type() == 'tuple')
    if split then
      for i, value in ipairs(children(rhs)) do values[i] = walk(ctx, value) end
    else values[1] = walk(ctx, rhs) end
    for i, target in ipairs(children(lhs)) do write(ctx, target, values[split and i or 1]) end
    return {}
  end
  local result = write(ctx, lhs, walk(ctx, rhs), local_var, compound)
  if rhs and rhs:type() == 'new_expression' then result[1].class = text(ctx, field(rhs, 'constructor')) end
  return result
end

local mutations = {
  python = { append = true, extend = true, insert = true, update = true, sort = true, pop = true, add = true },
  typescript = { push = true, unshift = true, splice = true, pop = true, sort = true, add = true, set = true },
}

local function call(ctx, node)
  local callee = field(node, 'function') or field(node, 'name') or field(node, 'constructor')
  if not callee then return operands(ctx, node) end
  local args = {}
  for _, arg in ipairs(children(field(node, 'arguments'))) do
    local kw = arg:type() == 'keyword_argument'
    args[#args + 1] = { name = kw and text(ctx, field(arg, 'name')) or nil,
      values = walk(ctx, kw and field(arg, 'value') or arg) }
  end
  local v = vertex(ctx, callee, '調用')
  local receiver = members[callee:type()] and callee:named_child(0)
  local owner = receiver and text(ctx, receiver)
  local lang = ctx.file.lang
  local info = { site = v, ctx = ctx, args = args, receiver = owner and ctx.env[owner],
    construct = node:type() == 'new_expression' }
  ctx.file.calls[#ctx.file.calls + 1] = info
  -- 容器内容可能改变，区别于变量重新绑定。用户自定义的同名方法只能保守估计。
  local mutators = mutations[lang] or {}
  if owner and mutators[v.name:match('%.([%w_]+)$')] then
    info.mutation = owner
  elseif lang == 'lua' and (v.name == 'table.insert' or v.name == 'table.remove') and args[1] and args[1].values[1] then
    info.mutation = args[1].values[1].name
  end
  if info.mutation then ctx.env[info.mutation] = { v } end
  return { v }
end

-- 分支分别求值，汇合处保留所有可达的最后一次写入，循环只展开一轮。
local function branch(ctx, node, loop)
  local yes = scope(ctx)
  if loop then
    walk(yes, field(node, 'initializer'))
    local source = walk(yes, field(node, 'right'))
    local lhs, clause = field(node, 'left'), field(node, 'clause')
    if clause and clause:type() == 'for_generic_clause' then
      lhs, source = clause:named_child(0), walk(yes, clause:named_child(1))
    elseif clause and clause:type() == 'for_numeric_clause' then
      lhs, source = field(clause, 'name'), walk(yes, field(clause, 'start'))
    end
    if lhs then
      local multiple = lhs:type() == 'pattern_list' or lhs:type() == 'variable_list' or lhs:type() == 'array_pattern'
      for _, target in ipairs(multiple and children(lhs) or { lhs }) do
        write(yes, target, source, ctx.file.lang ~= 'python')
      end
    end
  end
  local condition = field(node, 'condition')
  if node:type():match('^preproc_') then
    local alt = field(node, 'alternative')
    for _, child in ipairs(children(node)) do
      if child ~= condition and child ~= alt then walk(yes, child) end
    end
  else
    if condition then connect(walk(yes, condition), vertex(ctx, node, '判斷', '條件', 2), '判斷') end
    walk(yes, field(node, 'consequence') or field(node, 'body'))
  end
  walk(yes, field(node, 'increment') or field(node, 'update'))
  -- Python 和 Lua 将 elif / elseif 存成并列节点，各分支都从入口求值。
  local paths, fallback = { yes }, false
  for _, alt in ipairs(node:field('alternative')) do
    local other = scope(ctx)
    if alt:type() == 'elif_clause' or alt:type() == 'elseif_statement' then
      connect(walk(other, field(alt, 'condition')), vertex(other, alt, '判斷', '條件', 4), '判斷')
      walk(other, field(alt, 'consequence'))
    else
      walk(other, alt)
      fallback = true
    end
    paths[#paths + 1] = other
  end
  if not fallback then paths[#paths + 1] = scope(ctx) end
  local joined
  for _, path in ipairs(paths) do
    if not path.terminated then
      for name in pairs(path.locals) do path.env[name] = ctx.env[name] end
      if joined then merge(joined, path.env) else joined = path.env end
    end
  end
  if joined then ctx.env = joined else ctx.terminated = true end
  return {}
end

local function imports(ctx, node)
  local file = ctx.file
  local kind = node:type()
  if kind == 'preproc_include' then
    local header = text(ctx, field(node, 'path')):match('^"(.+%.h)"$')
    if header then table.insert(file.headers, header) end
  elseif file.lang == 'python' then
    local mod = text(ctx, field(node, 'module_name')):gsub('^%.', ''):gsub('%.', '/')
    for _, item in ipairs(node:field('name')) do
      local name = text(ctx, field(item, 'name') or item)
      local alias = text(ctx, field(item, 'alias') or field(item, 'name') or item)
      if kind == 'import_statement' then file.modules[alias] = name:gsub('%.', '/')
      else file.imports[alias] = { mod, name } end
    end
  else
    local mod = text(ctx, field(node, 'source')):sub(2, -2)
    if not mod:match('^%.') then return end
    local function specifiers(n)
      if n:type() == 'import_specifier' then
        local id = field(n, 'name')
        file.imports[text(ctx, field(n, 'alias') or id)] = { mod, text(ctx, id) }
      elseif n:type() == 'identifier' and n:parent():type() == 'import_clause' then
        file.modules[text(ctx, n)] = mod
      else
        for _, child in ipairs(children(n)) do specifiers(child) end
      end
    end
    specifiers(node)
  end
  return {}
end

walk = function(ctx, node)
  if not node then return {} end
  local k = node:type()
  if k == 'import_statement' or k == 'import_from_statement' or k == 'preproc_include' then
    return imports(ctx, node)
  end
  if ignore[k] then return {} end
  if k == 'field' and ctx.file.lang == 'lua' and node:child(0) and node:child(0):type() ~= '[' then
    return walk(ctx, field(node, 'value'))
  end
  if k == 'class_definition' or k == 'class_declaration' then
    local class = scope(ctx)
    class.class = true
    walk(class, field(node, 'body'))
    if ctx.file.lang == 'typescript' then
      local id = field(node, 'name')
      if id then
        class.functions.head = vertex(ctx, id, '類')
        ctx.file.classes[text(ctx, id)] = class.functions
      end
      local parent = node:parent()
      if parent and parent:type() == 'export_statement' and text(ctx, parent):match('^export%s+default%s') then
        ctx.file.default_class = class.functions
      end
    end
    return {}
  end
  if funcs[k] then return define(ctx, node) end
  if assignments[k] then return assignment(ctx, node) end
  if calls[k] then return call(ctx, node) end
  if k == 'if_statement' or (ctx.func and (k == 'preproc_if' or k == 'preproc_ifdef' or k == 'preproc_elif')) then
    return branch(ctx, node)
  end
  if k == 'for_statement' or k == 'for_in_statement' or k == 'while_statement' then return branch(ctx, node, true) end
  if k == 'identifier' or members[k] or k == 'shorthand_property_identifier' then
    local v = vertex(ctx, node, '讀取')
    local defs = ctx.env[v.name]
    if members[k] and not defs then defs = walk(ctx, node:named_child(0)) end
    connect(defs, v, defs and #defs > 1 and '分支候選' or '讀取')
    return { v }
  end
  if constants[k] then
    local name = text(ctx, node)
    local v = vertex(ctx, node, '常量', vim.fn.strcharpart(name, 0, 36))
    if k == 'table_constructor' or k == 'dictionary' or k == 'list' or k == 'object' or k == 'array' then
      v.kind = '構造'
      connect(operands(ctx, node), v, '元素')
    end
    return { v }
  end
  if k == 'return_statement' and ctx.func then
    local v = vertex(ctx, node, '返回', ctx.func.name, 6)
    connect(operands(ctx, node), v, '返回值')
    table.insert(ctx.func.returns, v)
    ctx.terminated = true
    return {}
  end
  if k == 'assert_statement' or k == 'throw_statement' then
    connect(operands(ctx, node), vertex(ctx, node, '判斷', k:match('^%a+'), 5), '判斷')
    return {}
  end
  if blocks[k] then
    local inner = ctx
    if k == 'compound_statement' or k == 'statement_block' or (k == 'block' and ctx.file.lang == 'lua') then
      inner = scope(ctx)
    end
    for _, child in ipairs(children(node)) do
      walk(inner, child)
      if inner.terminated then break end
    end
    if inner ~= ctx then propagate(ctx, inner); ctx.terminated = inner.terminated end
    return {}
  end
  return operands(ctx, node)
end

local function resolve(info, load)
  local ctx, name = info.ctx, info.site.name
  local file, scope_ctx = ctx.file, ctx
  while scope_ctx do
    if scope_ctx.functions[name] then return scope_ctx.functions[name] end
    scope_ctx = scope_ctx.parent
  end
  if info.construct and file.classes[name] then return file.classes[name] end
  local mod, member = name:match('^([%w_]+)%.([%w_]+)$')
  if member and file.lang == 'typescript' then
    local defs = info.receiver
    if defs and #defs == 1 and defs[1].class then mod = defs[1].class end
    if file.classes[mod] then return file.classes[mod]['this.' .. member] end
  end
  local imported = file.imports[name] or (file.modules[mod] and { file.modules[mod], member })
  if imported then
    local path = imported[1]
    if file.lang == 'typescript' then path = path:gsub('%.js$', ''):gsub('%.ts$', '') end
    local other
    if file.lang == 'lua' then
      -- Neovim 的 require 按 lua/ 定位模块，嵌套模块常在 ../foo/init.lua。
      local base = file.path:match('^(.*/lua)/') or vim.fs.dirname(file.path)
      other = load(file, path .. '.lua', base) or load(file, path .. '/init.lua', base)
    else
      other = load(file, path .. (file.lang == 'python' and '.py' or '.ts'))
    end
    if not other then return end
    local id = imported[2]
    if info.construct then return other.classes[id] or other.default_class end
    if member and file.lang == 'typescript' and other.default_class then
      return other.default_class['this.' .. member]
    end
    if file.lang == 'lua' then
      local export = other.source:match('return%s+([%w_]+)%s*;?%s*$')
      if export then return other.functions[export .. '.' .. id] end
    end
    return other.functions[id]
  end
  for _, header in ipairs(file.headers) do
    for _, path in ipairs({ header, (header:gsub('%.h$', '.c')) }) do
      local other = load(file, path)
      if other and other.functions[name] then return other.functions[name] end
    end
  end
end

local function link(info, fn)
  local site = info.site
  if info.construct then
    site.kind = '構造實例'
    if fn then edge(fn.head, site, '構造聲明') end
    for _, arg in ipairs(info.args) do connect(arg.values, site, '構造實參') end
  elseif fn then
    site.supplied = {}
    if fn.bound then connect(info.receiver, fn.params[1], '接收者', site, 'enter') end
    for i, arg in ipairs(info.args) do
      local index = fn.bound and i + 1 or i
      local param = arg.name and fn.by_name[arg.name] or (not arg.name and fn.params[index])
      if param then
        site.supplied[param] = true
        connect(arg.values, param, '傳入 ' .. fn.name, site, 'enter')
      end
    end
    connect(fn.returns, site, '調用結果', site, 'leave')
    if fn.head then table.insert(fn.head.down, { to = site, why = '調用處' }) end
  else
    site.kind = info.mutation and '可能修改' or '未解析調用'
    connect(info.receiver, site, '接收者')
    for _, arg in ipairs(info.args) do connect(arg.values, site, '實參·候選') end
  end
end

local function parse(path, source, lang, budget)
  local file = { source = source, budget = budget, lines = vim.split(source, '\n', { plain = true }),
    path = path, lang = lang, nodes = {}, calls = {}, modules = {}, imports = {}, headers = {}, functions = {}, classes = {} }
  local parser = ts.get_string_parser(source, lang)
  local root = parser:parse()[1]:root()
  walk({ file = file, env = {}, functions = file.functions, locals = {} }, root)
  return file
end

-- 只读项目内显式导入的邻近源文件。使用编辑中的内容，不执行 import / require。
M.limit = 200 * 1024
local function realpath(path)
  return paths.normalize(vim.uv.fs_realpath(path))
end

function M.build(path, source, lang, root)
  if #source > M.limit then error('數據流僅分析 200 KiB 以內的文件', 0) end
  local budget = { left = 40000 }
  local main = parse(paths.normalize(path), source, lang, budget)
  local files, known, bytes = { main }, { [realpath(path) or path] = main }, #source
  root = root and realpath(root)
  if paths.boundary(root) then root = nil end
  local function load(file, relative, base)
    if not root or not relative:match('^[%w_./%-]+$') then return end
    local path = vim.fs.joinpath(base or vim.fs.dirname(file.path), relative)
    local real = realpath(path)
    if not real or not vim.startswith(real, root .. '/') then return end
    if known[real] ~= nil then return known[real] end
    local stat = vim.uv.fs_stat(real)
    if not stat or stat.type ~= 'file' or stat.size > M.limit or #files >= 7 or bytes + stat.size > 512 * 1024 then return end
    known[real] = false
    local buf = vim.fn.bufnr(real)
    local lines = buf > 0 and vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      or vim.fn.readfile(real)
    local content = table.concat(lines, '\n')
    if #content > M.limit then return end
    bytes = bytes + #content
    local other = parse(real, content, lang, budget)
    known[real] = other
    files[#files + 1] = other
    return other
  end
  for _, file in ipairs(files) do
    for _, info in ipairs(file.calls) do link(info, resolve(info, load)) end
  end
  return main.nodes, #files
end

return M
