-- LuaLS 只提供定义和引用。Tree-sitter 区分真实调用、普通引用和所属函数。
local M = {}
local api, ts = vim.api, vim.treesitter
local function file(uri, cache)
  if not uri or not uri:match('^file:') then return end
  if cache[uri] then return cache[uri] end
  local path = vim.uri_to_fname(uri)
  local buf = vim.fn.bufnr(path)
  local lines
  if buf > 0 and api.nvim_buf_is_loaded(buf) then
    lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  elseif vim.fn.filereadable(path) == 1 and vim.fn.getfsize(path) < 2097152 then
    lines = vim.fn.readfile(path)
  end
  if not lines then return end
  local text = table.concat(lines, '\n')
  local root = ts.get_string_parser(text, 'lua'):parse()[1]:root()
  cache[uri] = { uri = uri, root = root, lines = lines, text = text }
  return cache[uri]
end

local function point(doc, pos, enc)
  local col = vim.str_byteindex(doc.lines[pos.line + 1] or '', enc, pos.character, false)
  return doc.root:named_descendant_for_range(pos.line, col, pos.line, col)
end

local function field(node, key) return node:field(key)[1] end
local function leaf(node)
  if not node then return end
  return field(node, 'field') or field(node, 'method') or node
end

local function range(doc, node, enc)
  local r, c, er, ec = node:range()
  return { start = { line = r, character = vim.str_utfindex(doc.lines[r + 1] or '', enc, c, false) },
    ['end'] = { line = er, character = vim.str_utfindex(doc.lines[er + 1] or '', enc, ec, false) } }
end

local function owner(node)
  while node and node:type() ~= 'function_declaration' and node:type() ~= 'function_definition' do
    node = node:parent()
  end
  return node
end

-- local f = function() end 与 function t:f() end 的名字位于不同的语法节点。
local function assignment(node)
  local left, right = node:named_child(0), node:named_child(1)
  if not left or not right or left:named_child_count() ~= 1 or right:named_child_count() ~= 1 then return end
  local fn = right:named_child(0)
  if fn:type() == 'function_definition' then return fn, leaf(left:named_child(0)) end
end

local function declared(token)
  local node = token
  while node do
    if node:type() == 'function_declaration' then
      if leaf(field(node, 'name')) == token then return node end
      return
    end
    if node:type() == 'assignment_statement' then
      local fn, name = assignment(node)
      if name == token then return fn end
      return
    end
    node = node:parent()
  end
end

local function item(doc, node, enc, fallback)
  local name = node and leaf(field(node, 'name'))
  if node and node:type() == 'function_definition' and node:parent():type() == 'expression_list' then
    local parent = node:parent():parent()
    if parent:type() == 'assignment_statement' then name = select(2, assignment(parent)) end
  end
  if node and node:type() == 'function_definition' and not name then
    local parent = node:parent()
    -- 只有裸字段名可查引用；[key] 是键表达式，并不是函数名。
    if parent:type() == 'field' and parent:child(0):type() == 'identifier' then name = field(parent, 'name') end
    -- 回调没有可查引用的名字时，以函数自身区分调用者。用调用点会重新查到被调者。
    if not name then
      return { name = '匿名函數', anonymous = true, kind = 12, uri = doc.uri,
        selectionRange = range(doc, node:child(0), enc), range = range(doc, node, enc) }
    end
  end
  name = name or fallback
  if not name then return end
  local span = range(doc, name, enc)
  return { name = ts.get_node_text(name, doc.text), kind = 12, uri = doc.uri,
    selectionRange = span, range = node and range(doc, node, enc) or span }
end

local function request(client, buf, method, params, done)
  if not client:request('textDocument/' .. method, params, function(_, result)
    done(type(result) == 'table' and result or {})
  end, buf) then
    done({})
  end
end

local function definition(client, buf, uri, pos, cache, done)
  local params = { textDocument = { uri = uri }, position = pos }
  request(client, buf, 'definition', params, function(result)
    -- LuaLS 对赋值形式同时返回变量和函数体，只合并同一个函数的结果。
    local symbol, found
    for _, loc in ipairs(result.uri and { result } or result) do
      local target = loc.targetUri or loc.uri
      local doc = file(target, cache)
      if not doc then return done() end
      local token = point(doc, (loc.targetSelectionRange or loc.range).start, client.offset_encoding)
      local fn = declared(token)
      if token and token:type() == 'function_definition' then fn = token end
      if not fn or (found and (found ~= fn or symbol.uri ~= target)) then return done() end
      found, symbol = fn, item(doc, fn, client.offset_encoding, token)
    end
    if symbol then symbol.lookup = params end
    done(symbol)
  end)
end

function M.prepare(client, buf, callback)
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  local cache = {}
  definition(client, buf, params.textDocument.uri, params.position, cache, function(symbol)
    if not symbol then
      local doc = file(params.textDocument.uri, cache)
      local token = doc and point(doc, params.position, client.offset_encoding)
      local fn = declared(token)
      if fn then symbol = item(doc, fn, client.offset_encoding, token) end
    end
    callback({ [client.id] = { result = { symbol } } })
  end)
end

local function incoming(client, buf, symbol, cache, done)
  local params = vim.tbl_extend('force', symbol.lookup or {
    textDocument = { uri = symbol.uri }, position = symbol.selectionRange.start,
  }, { context = { includeDeclaration = false } })
  request(client, buf, 'references', params, function(results)
    local calls = {}
    for _, loc in ipairs(results) do
      local doc = file(loc.uri, cache)
      local token = doc and point(doc, loc.range.start, client.offset_encoding)
      local parent = token and token:parent()
      if parent and (parent:type() == 'dot_index_expression' or parent:type() == 'method_index_expression') then
        parent = parent:parent()
      end
      if parent and parent:type() == 'function_call' and leaf(field(parent, 'name')) == token then
        local fn = owner(parent)
        local caller = item(doc, fn, client.offset_encoding, token)
        if not fn then
          caller.name = vim.fs.basename(vim.uri_to_fname(loc.uri))
          caller.module = true
        end
        calls[#calls + 1] = { from = caller, fromRanges = { range(doc, token, client.offset_encoding) } }
      end
    end
    done(nil, calls)
  end)
end

function M.query(client, buf, symbol, upstream, done, active)
  local cache = {}
  if symbol.module or symbol.anonymous then return done(nil, {}) end
  if upstream then return incoming(client, buf, symbol, cache, done) end
  local doc = file(symbol.uri, cache)
  local fn = doc and declared(point(doc, symbol.selectionRange.start, client.offset_encoding))
  if not fn then return done(nil, {}) end
  local sites, calls = {}, {}
  local query = ts.query.parse('lua', '(function_call name: (_) @call)')
  for _, expr in query:iter_captures(fn, doc.text) do
    if owner(expr) == fn then sites[#sites + 1] = range(doc, leaf(expr), client.offset_encoding) end
  end
  local function resolve(i)
    if not active() then return done('cancelled') end
    if not sites[i] then return done(nil, calls) end
    definition(client, buf, doc.uri, sites[i].start, cache, function(target)
      if target then calls[#calls + 1] = { to = target, fromRanges = { sites[i] } } end
      resolve(i + 1)
    end)
  end
  resolve(1)
end

return M
