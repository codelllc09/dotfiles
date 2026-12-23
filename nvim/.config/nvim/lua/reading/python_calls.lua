-- Pyright 有时只返回重导出的模块或别名所在的赋值行。
local M = {}
local fn, api = vim.fn, vim.api
local paths = require('reading.paths')
local kinds = vim.lsp.protocol.SymbolKind

-- 只沿单纯的名称绑定追踪。工厂调用、下标、条件表达式等都不能当作实现。
local function alias_target(line, first, last, encoding)
  local ok, parser = pcall(vim.treesitter.get_string_parser, line, 'python')
  if not ok or not parser then return end
  local trees = parser:parse()
  if not trees or not trees[1] then return end
  local root = trees[1]:root()
  local stmt = root:named_child(0)
  if root:has_error() or not stmt or stmt:type() ~= 'expression_statement' then return end
  local assign = stmt:named_child(0)
  if not assign or assign:type() ~= 'assignment' then return end
  local left, right = assign:field('left')[1], assign:field('right')[1]
  if not left or left:type() ~= 'identifier' or not right then return end
  local _, a, _, b = left:range()
  if first ~= a or last ~= b then return end
  local target = right:type() == 'attribute' and right:field('attribute')[1] or right
  while right and right:type() == 'attribute' do right = right:field('object')[1] end
  if not right or right:type() ~= 'identifier' or not target then return end
  local _, col = target:start()
  return { name = vim.treesitter.get_node_text(target, line), character = vim.str_utfindex(line, encoding, col),
    text = vim.treesitter.get_node_text(assign, line) }
end

-- Pyright 对重导出的名字有时会把导入语句的列号配给调用者的文件。
-- 用实际文本核对两个端点，不能只凭名字和 .py 后缀替换原声明。
function M.definition(uri, range, name, encoding, follow)
  if not uri or not uri:match('^file:.*%.pyi?$') or not range then return end
  local a, b = range.start, range['end']
  if not a or not b or a.line ~= b.line or a.line < 0 or a.character < 0 or b.character <= a.character then return end
  local file = vim.uri_to_fname(uri)
  local buf = fn.bufnr(file)
  local line
  if buf > 0 and api.nvim_buf_is_loaded(buf) and paths.key(api.nvim_buf_get_name(buf)) == paths.key(file) then
    line = api.nvim_buf_get_lines(buf, a.line, a.line + 1, false)[1]
  elseif fn.filereadable(file) == 1 then
    line = fn.readfile(file, '', a.line + 1)[a.line + 1]
  end
  if not line or b.character > vim.str_utfindex(line, encoding) then return end
  local first = vim.str_byteindex(line, encoding, a.character)
  local last = vim.str_byteindex(line, encoding, b.character)
  if line:sub(first + 1, last) ~= name or line:sub(last + 1):match('^[%w_]') then return end
  local prefix = line:sub(1, first)
  if prefix:match('^%s*class%s+$') then return kinds.Class end
  if prefix:match('^%s*def%s+$') or prefix:match('^%s*async%s+def%s+$') then
    return kinds.Function
  end
  if follow and prefix:match('^%s*$') then return nil, alias_target(line, first, last, encoding) end
end

local function requester(buf, client, active, fail)
  return function(method, params, handle)
    if not active() then return end
    local sent = client:request('textDocument/' .. method, params, function(err, result)
      if not active() then return end
      if err then return fail() end
      handle(type(result) == 'table' and result or {})
    end, buf)
    if not sent then fail() end
  end
end

-- 联合类型的同名方法：Pyright 的调用层级可能只选中最后一个类。
-- 在定义处分别确认实现，多个重载若指向同一实现，由调用树按位置去重。
function M.methods(buf, client, primary, active, done)
  local encoding = client.offset_encoding
  local function fallback() done({ primary }) end
  local request = requester(buf, client, active, fallback)
  request('definition', vim.lsp.util.make_position_params(0, encoding), function(locations)
    if #locations < 2 or #locations > 8 then return fallback() end
    local items, positions = { primary }, {}
    for _, loc in ipairs(locations) do
      local uri, range = loc.targetUri or loc.uri, loc.targetSelectionRange or loc.range
      if not uri or not uri:match('%.py$') or M.definition(uri, range, primary.name, encoding) ~= kinds.Function then
        return fallback()
      end
      positions[#positions + 1] = { textDocument = { uri = uri }, position = range.start }
    end
    local function matches(pos, item)
      return pos.textDocument.uri == item.uri and vim.deep_equal(pos.position, item.selectionRange.start)
    end
    local function known(item)
      return vim.iter(positions):any(function(pos) return matches(pos, item) end)
    end
    if not known(primary) then return fallback() end
    local function step(i)
      local pos = positions[i]
      if not pos then return done(items) end
      if matches(pos, primary) then return step(i + 1) end
      request('prepareCallHierarchy', pos, function(result)
        local item = result[1]
        if #result ~= 1 or item.kind ~= kinds.Method or item.name ~= primary.name
          or item.uri ~= pos.textDocument.uri or not known(item) then return fallback() end
        items[#items + 1] = item
        step(i + 1)
      end)
    end
    step(1)
  end)
end

-- 先查赋值位置，再在原文件、原作用域内向 Pyright 查询右值的调用层级。
-- 连续别名串行处理。候选不全、循环或超出预算时保留原始定义列表。
function M.recover(buf, client, name, active, done)
  local encoding = client.offset_encoding
  local symbols, paths, queue = {}, {}, {}
  local function add(symbol, path)
    symbols[#symbols + 1] = symbol
    paths[#symbols] = path
  end
  local request = requester(buf, client, active, function() done({}) end)
  local step
  local function definitions(params, word, path)
    request('definition', params, function(locations)
      if locations.uri then locations = { locations } end
      if #locations == 0 then return done({}) end
      local seen = {}
      for _, loc in ipairs(locations) do
        local uri, range = loc.targetUri or loc.uri, loc.targetSelectionRange or loc.range
        local kind, target = M.definition(uri, range, word, encoding, true)
        if kind then
          add({ name = word, kind = kind, uri = uri, range = range, selectionRange = range }, path)
        elseif target then
          local key = table.concat({ uri, range.start.line, range.start.character }, ':')
          if not seen[key] then
            -- 不同分支可能经过同一个别名，只在当前路径中判环。
            if #queue >= 8 or vim.iter(path):any(function(hop) return hop.key == key end) then return done({}) end
            seen[key] = true
            local chain = vim.list_slice(path)
            chain[#chain + 1] = { key = key, uri = uri, range = range, name = word, text = target.text }
            queue[#queue + 1] = { word = target.name, path = chain, params = {
              textDocument = { uri = uri }, position = { line = range.start.line, character = target.character },
            } }
          end
        else
          return done({})
        end
      end
      step()
    end)
  end
  local index = 0
  step = function()
    index = index + 1
    local next_alias = queue[index]
    if not next_alias then return done(symbols, paths) end
    request('prepareCallHierarchy', next_alias.params, function(items)
      if #items == 0 or items[1].kind == kinds.Module then
        return definitions(next_alias.params, next_alias.word, next_alias.path)
      end
      for _, item in ipairs(items) do
        if not M.definition(item.uri, item.selectionRange, item.name, encoding) then return done({}) end
        add(item, next_alias.path)
      end
      step()
    end)
  end
  definitions(vim.lsp.util.make_position_params(0, encoding), name, {})
end

return M
