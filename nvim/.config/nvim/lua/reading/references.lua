local M = {}
local ui = require('reading.ui')
local paths = require('reading.paths')
local fn = vim.fn

local function key(uri, range)
  return table.concat({ uri, range.start.line, range.start.character }, ':')
end

function M.category(path, root)
  local rel = paths.relative(path, root)
  if not rel then return '外部' end
  rel = rel:lower()
  local name = fn.fnamemodify(rel, ':t')
  if rel:match('/tests?/') or rel:find('/__tests__/', 1, true) or name:match('^test_')
    or name:match('_test%.') or name:match('%.spec%.') or name:match('%.test%.') then return '測試' end
  return '項目'
end

-- DocumentSymbol 给出整个函数的范围。同名方法用文件和起始位置区分。
function M.owner(symbols, pos)
  local label, start = '文件頂層', '-'
  local function visit(children, path)
    for _, s in ipairs(children or {}) do
      local r = s.range or (s.location and s.location.range)
      if r and (r.start.line < pos.line or (r.start.line == pos.line and r.start.character <= pos.character))
        and (r['end'].line > pos.line or (r['end'].line == pos.line and r['end'].character > pos.character)) then
        local parent = path or s.containerName
        local name = (parent and parent ~= '' and parent .. '.' or '') .. s.name
        if s.kind == 5 or s.kind == 6 or s.kind == 9 or s.kind == 12 or s.kind == 23 then
          label, start = name, r.start.line .. ':' .. r.start.character
        end
        visit(s.children, name)
      end
    end
  end
  if not symbols then return '文件', '-' end
  visit(symbols)
  return label, start
end

local function show(picker, symbol, items)
  local group, usage = '全部', '全部'
  local collapsed = {}
  local function title()
    return ('引用 · %s  |  %s · %s'):format(symbol, group, usage)
  end
  local function accepts(item, category, role)
    return (category == '全部' or category == item.category)
      and (role == '全部' or role == item.role or role == item.access)
  end
  local function grouped()
    local buckets, order, flat = {}, {}, {}
    for _, item in ipairs(items) do
      if accepts(item, group, usage) then
        local id = item.bucket
        if not buckets[id] then
          order[#order + 1] = id
          buckets[id] = {}
        end
        table.insert(buckets[id], item)
      end
    end
    for _, id in ipairs(order) do
      local rows = buckets[id]
      local first = rows[1]
      flat[#flat + 1] = {
        header = true, bucket = id, owner = first.owner, count = #rows,
        text = first.owner .. ' ' .. first.file, file = first.file, pos = first.pos, end_pos = first.end_pos,
      }
      if not collapsed[id] then vim.list_extend(flat, rows) end
    end
    return flat
  end
  local function fold(p, item, close)
    if not item then return end
    collapsed[item.bucket] = close
    if p.input:get() ~= '' then p.input:set('') end
    ui.refresh(p, item.bucket)
  end
  local function cycle(p, categories)
    local options = categories and { '全部', '項目', '測試', '外部' } or { '全部', '聲明', '讀', '寫', '引用' }
    local current = categories and group or usage
    for i, option in ipairs(options) do
      if option == current then
        for step = 1, #options do
          local value = options[(i - 1 + step) % #options + 1]
          local g, r = categories and value or group, categories and usage or value
          if vim.iter(items):any(function(item) return accepts(item, g, r) end) then
            group, usage = g, r
            p.title = title()
            ui.refresh(p)
            return
          end
        end
      end
    end
  end
  picker(nil, title(), {
    preview = ui.preview,
    finder = grouped, matcher = { sort = false },
    format = function(item)
      if item.header then
        return { { collapsed[item.bucket] and '▸ ' or '▾ ', 'DiagnosticHint' },
          { item.owner, 'Function' }, { '  ×' .. item.count .. '  ', 'DiagnosticInfo' },
          { fn.fnamemodify(item.file, ':~:.'), 'Comment' } }
      end
      local color = ({ ['讀'] = 'DiagnosticInfo', ['寫'] = 'DiagnosticWarn', ['聲明'] = 'DiagnosticOk' })[item.role]
      local label = item.role == '聲明' and item.access and ('聲明·' .. item.access) or item.role
      return { { '  ' .. item.category .. '  ', 'Comment' },
        { label .. string.rep(' ', 9 - fn.strdisplaywidth(label)), color or 'Identifier' },
        { item.pos[1] .. '  ', 'Directory' },
        { vim.trim(item.line), 'Normal' } }
    end,
    win = ui.keys({ ['<Tab>'] = 'role', ['<c-g>'] = 'scope', ['<c-h>'] = 'fold', ['<c-l>'] = 'unfold' }),
    actions = {
      role = function(p) cycle(p, false) end, scope = function(p) cycle(p, true) end,
      fold = function(p, item) fold(p, item, true) end, unfold = function(p, item) fold(p, item, false) end,
    },
    jump = { tagstack = true }, layout = ui.layout('Ctrl+h/l 收展  ·  Tab 用途  ·  Ctrl+g 來源  ·  ↵ 進入'),
  })
end

-- references 没有读写类型。按 URI 和精确位置合并 definition 与 documentHighlight；
-- 未提供语义信息的结果保留为“引用”，不从运算符或变量名猜测。
function M.open(buf, clients, active, picker)
  local symbol = fn.expand('<cword>')
  local root = vim.fs.root(buf, '.git') or clients[1].root_dir or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
  local pending, result, seen = 1, {}, {}
  local function finish()
    pending = pending - 1
    if pending ~= 0 or not active() then return end
    if #result == 0 then return vim.notify('沒有找到引用') end
    show(picker, symbol, result)
  end
  for _, client in ipairs(clients) do
    local position = vim.lsp.util.make_position_params(0, client.offset_encoding)
    local definitions, access, refs, symbols, waiting = {}, {}, {}, {}, 1
    local function complete()
      waiting = waiting - 1
      if waiting ~= 0 or not active() then return end
      for _, loc in ipairs(vim.lsp.util.locations_to_items(refs, client.offset_encoding)) do
        local id = key(loc.user_data.uri, loc.user_data.range)
        if not seen[id] then
          seen[id] = true
          local file = paths.normalize(loc.filename)
          local category = M.category(file, root)
          local role = definitions[id] and '聲明' or access[id] or '引用'
          local owner, start = M.owner(symbols[loc.user_data.uri], loc.user_data.range.start)
          result[#result + 1] = {
            owner = owner, bucket = paths.key(file) .. ':' .. start,
            text = table.concat({ owner, category, role, file, loc.text }, ' '), line = loc.text,
            file = file, pos = { loc.lnum, loc.col - 1 }, end_pos = { loc.end_lnum, loc.end_col - 1 },
            role = role, access = access[id], category = category,
          }
        end
      end
      finish()
    end
    local function request(method, params, receive)
      if not client:supports_method(method, buf) then return end
      waiting = waiting + 1
      local ok = client:request(method, params, function(err, rows)
        if not active() then return end
        if not err and type(rows) == 'table' then receive(rows) end
        complete()
      end, buf)
      if not ok then complete() end
    end
    pending = pending + 1
    request('textDocument/definition', position, function(defs)
      for _, loc in ipairs(vim.islist(defs) and defs or { defs }) do
        definitions[key(loc.uri or loc.targetUri, loc.range or loc.targetSelectionRange)] = true
      end
    end)
    request('textDocument/references', vim.tbl_extend('force', position, {
      context = { includeDeclaration = true },
    }), function(rows)
      refs = rows
      local files, count = {}, 0
      for _, ref in ipairs(refs) do
        -- 限制跨文件查询，始终优先分析当前文件。
        if not files[ref.uri] and (count < 10 or ref.uri == position.textDocument.uri) then
          files[ref.uri], count = true, count + 1
          request('textDocument/documentSymbol', { textDocument = { uri = ref.uri } }, function(list)
            symbols[ref.uri] = list
          end)
          request('textDocument/documentHighlight', {
            textDocument = { uri = ref.uri }, position = ref.range.start,
          }, function(marks)
            local b = fn.bufnr(vim.uri_to_fname(ref.uri))
            for _, mark in ipairs(marks) do
              local kind = require('reading.highlights').access(b > 0 and b or nil, mark, client.offset_encoding)
              access[key(ref.uri, mark.range)] = ({ [2] = '讀', [3] = '寫' })[kind]
            end
          end)
        end
      end
    end)
    complete()
  end
  finish()
end

return M
