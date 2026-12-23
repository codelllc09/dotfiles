-- ts_ls 在接口调用处只给方法签名。implementation 返回的位置可能在未打开的文件中，
-- 此时 prepareCallHierarchy 会返回空；按语法树核对名字和方法体后再作为独立候选。
local api, ts = vim.api, vim.treesitter
local paths = require('reading.paths')
local M = {}

local function document(uri, docs)
  if docs[uri] then return docs[uri] end
  if not uri:match('^file:.*%.[cm]?ts$') then return end
  local file = vim.uri_to_fname(uri)
  local buf = vim.fn.bufnr(file)
  local lines
  if buf > 0 and api.nvim_buf_is_loaded(buf) and paths.key(api.nvim_buf_get_name(buf)) == paths.key(file) then
    if api.nvim_buf_get_offset(buf, api.nvim_buf_line_count(buf)) > 524288 then return end
    lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  else
    local stat = vim.uv.fs_stat(file)
    if not stat or stat.type ~= 'file' or stat.size > 524288 then return end
    local ok, data = pcall(vim.fn.readfile, file)
    if not ok then return end
    lines = data
  end
  local text = table.concat(lines, '\n')
  local ok, parser = pcall(ts.get_string_parser, text, 'typescript')
  if not ok or not parser then return end
  local tree = (parser:parse() or {})[1]
  if not tree then return end
  docs[uri] = { text = text, lines = lines, root = tree:root() }
  return docs[uri]
end

local function method(docs, uri, range, name, encoding)
  local pos = range and range.start
  local doc = pos and uri and document(uri, docs)
  local line = doc and doc.lines[pos.line + 1]
  if not line then return end
  local col = vim.str_byteindex(line, encoding, pos.character, false)
  local token = doc.root:named_descendant_for_range(pos.line, col, pos.line, col)
  if not token or ts.get_node_text(token, doc.text) ~= name then return end
  local row, start, last, finish = token:range()
  if row ~= pos.line or col ~= start or last ~= row or range['end'].line ~= row
    or finish ~= vim.str_byteindex(line, encoding, range['end'].character, false) then return end
  local parent = token:parent()
  if not parent or parent:field('name')[1] ~= token then return end
  if parent:type() == 'method_definition' then
    local block = parent:field('body')[1]
    if not block or block:missing() or block:has_error() then return end
  end
  local body = parent:parent()
  local outer = body and body:parent()
  local owner = outer and outer:field('name')[1]
  return parent:type(), owner and ts.get_node_text(owner, doc.text)
end

function M.resolve(buf, client, response, active, done)
  local docs, primary = {}, response.result[1]
  local kind, owner = method(docs, primary.uri, primary.selectionRange, primary.name, client.offset_encoding)
  if kind ~= 'method_signature' and kind ~= 'abstract_method_signature' then return done() end
  response.declaration, response.owners = true, { owner }
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  local retried = false
  local function result(err, locations)
    if not active() then return end
    if err then return done() end
    if locations == nil or locations == vim.NIL then locations = {} end
    if type(locations) ~= 'table' then return done() end
    if locations.uri then locations = { locations } end
    -- 冷启动时索引可能尚未就绪。只在空结果时重查一次。
    if #locations == 0 and not retried then
      retried = true
      return vim.defer_fn(function()
        if active() and not client:request('textDocument/implementation', params, result, buf) then done() end
      end, 120)
    end
    for i, loc in ipairs(locations) do
      if i > 8 then break end
      local uri, range = loc.targetUri or loc.uri, loc.targetSelectionRange or loc.range
      local ty, label = method(docs, uri, range, primary.name, client.offset_encoding)
      if ty == 'method_definition' then
        local idx = #response.result + 1
        response.owners[idx] = label
        response.result[idx] = {
          name = primary.name, kind = primary.kind, uri = uri, range = range, selectionRange = range,
        }
      end
    end
    response.partial = #locations > #response.result - 1
    done()
  end
  if not client:request('textDocument/implementation', params, result, buf) then done() end
end

return M
