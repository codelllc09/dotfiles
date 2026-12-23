-- 双向调用树。只展开用户选中的一层，调用点属于边，定义属于节点。
local M = {}
local fn, api = vim.fn, vim.api
local ui = require('reading.ui')
local paths = require('reading.paths')
local python = require('reading.python_calls')
local last = {}
local clang_attached = setmetatable({}, { __mode = 'k' })
local group = api.nvim_create_augroup('ReadingCallTree', { clear = true })
-- clangd 在新文件加入后才可能知道跨文件的定义和调用者。
api.nvim_create_autocmd('LspAttach', { group = group, callback = function(ev)
  local client = vim.lsp.get_client_by_id(ev.data.client_id)
  if not client or client.name ~= 'clangd' then return end
  clang_attached[client] = {}
  for _, tree in pairs(last) do
    if tree.roots[1].client == client then tree.retry = true end
  end
end })
api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'BufWritePost', 'FileChangedShellPost' }, {
  group = group,
  callback = function(ev)
    if vim.bo[ev.buf].buftype == '' and api.nvim_buf_get_name(ev.buf) ~= '' then last = {} end
  end,
})

local function identity(item)
  local pos = item.selectionRange.start
  return table.concat({ item.uri, pos.line, pos.character }, ':')
end

local function node(client, symbol, parent, site_uri, stubs)
  local builtin = client.name == 'pyright' and symbol.uri:match('%.pyi$')
    and require('reading.cpython').resolve(symbol, stubs)
  local n = {
    client = client, symbol = symbol, key = builtin and (symbol.uri .. '#' .. builtin.key) or identity(symbol), parent = parent,
    builtin = builtin,
    depth = parent and parent.depth + 1 or 0, sites = {}, site_uri = site_uri,
  }
  local ancestor = parent
  while ancestor do
    if n.key == ancestor.key then n.cycle = true; break end
    ancestor = ancestor.parent
  end
  return n
end

-- 别名可折叠、预览和跳转，但不算调用。真正的根节点仍向语言服务查询调用关系。
local function attach_aliases(root, path)
  if not path or #path == 0 then return root.key end
  local keys, child = { root.key }, root
  root.depth = #path
  for i = #path, 1, -1 do
    local hop = path[i]
    local binding = { binding = hop, client = root.client, depth = i - 1, sites = {},
      expanded = true, children = { child } }
    child.alias_parent = binding
    child = binding
    keys[#keys + 1] = hop.key .. ':' .. hop.text
  end
  root.entry = child
  return table.concat(keys, '|')
end

function M.format(item)
  local n = item.node or {}
  local pad = string.rep('  ', n.depth or 0)
  local file = fn.fnamemodify(item.file, ':t')
  if item.site then
    local line, first, last = item.line, item.pos[2], item.end_pos[2]
    local col = fn.strchars(line:sub(1, first)) + 1
    if item.pos[1] ~= item.end_pos[1] then last = #line end
    return { { pad .. '     │ ', 'Comment' }, { file .. ':' .. item.pos[1] .. ':' .. col .. '  ', 'DiagnosticInfo' },
      { line:sub(1, first):gsub('^%s+', ''), 'Normal' }, { line:sub(first + 1, last), 'DiagnosticWarn' },
      { line:sub(last + 1), 'Normal' } }
  end
  local arrow = (n.loading or n.indexing) and '…' or n.cycle and '↻' or n.expanded and '▾'
    or (n.children and #n.children == 0) and '·' or '▸'
  local stub = not n.native and (n.declaration or file:match('%.pyi$') or file:match('%.d%.[mc]?ts$') or n.runtime_key
    or item.file:match('^/usr/include/.*%.h$') or item.file:find('/lua_ls/meta/', 1, true))
  local prefix = n.binding and '別名' or n.ts_candidate and '候選' or item.origin and (stub and '聲明' or '定義')
    or n.candidate and '候選' or '  '
  local width = item.name_width or math.min(21, math.floor(vim.o.columns / 5))
  local gap = string.rep(' ', math.max(1, width - fn.strdisplaywidth(pad .. item.name)))
  local count = n.sites and #n.sites or 0
  local detail = item.note or (stub and '聲明' or '')
  if n.cycle then detail = '遞歸' elseif n.error then detail = '查詢失敗，可重試' end
  local suffix = { detail ~= '' and '  ' .. detail or '', 'Comment' }
  if item.origin and not item.note and not n.error then
    -- 长环境路径折叠中间部分，保留末尾的包名和模块目录。
    suffix = { '', resolve = function(available)
      local dir = fn.fnamemodify(item.file, ':h')
      if available < 9 or dir == fn.getcwd() or dir == '.' then return {} end
      return { { '  ' .. Snacks.picker.util.truncpath(dir, available - 4), 'SnacksPickerDir' } }
    end }
  end
  return {
    { prefix .. pad .. (item.origin and ' ' or '↳ ') .. arrow .. ' ',
      n.binding and 'DiagnosticWarn' or item.origin and 'DiagnosticOk' or 'Comment' },
    { item.name .. gap, n.binding and 'SnacksPickerFile' or 'Function' },
    { file .. ':' .. item.pos[1], item.origin and 'DiagnosticInfo' or 'SnacksPickerFile' },
    { count > 0 and ('  ×%d'):format(count) or '', 'DiagnosticHint' },
    suffix,
  }
end

local function location(n, tree)
  if tree.source and n.builtin and not n.implementation and not n.native and (not tree.incoming or not n.parent) then
    n.native = require('reading.cpython').cached(tree.source, n.builtin)
  end
  if n.native then return vim.tbl_extend('force', {}, n.native) end
  local lsp = require('snacks.picker.source.lsp')
  local item
  if n.binding then
    item = lsp.add_loc({ name = n.binding.text }, n.binding, n.client)
  else
    local symbol = n.implementation or n.symbol
    item = lsp.results_to_items(n.client, { symbol })[1]
    -- 同名下游方法带上声明类，区分别名、同名方法和递归。
    if n.owner then
      item.name = n.owner .. '.' .. item.name
    elseif n.candidate or n.entry or (tree.choices and not n.parent)
      or (tree.alias_names and tree.alias_names[item.name]) then
      local owner = (symbol.detail or ''):match('^class (%S+)')
      if owner then item.name = owner .. '.' .. item.name end
    end
  end
  item.file = paths.normalize(item.file)
  item.text = item.name .. ' ' .. fn.fnamemodify(item.file, ':t')
  local buf = fn.bufnr(item.file)
  if buf > 0 and api.nvim_buf_is_loaded(buf) then item.buf = buf end
  return item
end

local function flatten(tree)
  local items, candidates, width = {}, {}, 0
  local function visit(n)
    local item = location(n, tree)
    if tree.project and n.parent and not paths.relative(item.file, tree.root) then return end
    item.node, item.origin = n, not n.parent
    if item.origin and (tree.alias_names or tree.choices) then
      candidates[#candidates + 1] = item
      width = math.max(width, fn.strdisplaywidth(item.name) + 2 * n.depth)
    end
    if n.parent and tree.incoming and not n.native and #n.sites > 0 then
      item.incoming = true
      -- 像原来的 ri 一样直接定位调用行，展开时仍使用调用者的函数定义。
      require('snacks.picker.source.lsp').add_loc(item, { uri = n.site_uri, range = n.sites[1] }, n.client)
      item.file = paths.normalize(item.file)
    end
    items[#items + 1] = item
    if n.show_sites then
      for _, site in ipairs(n.locations or {}) do items[#items + 1] = site end
    end
    if n.expanded then
      for _, child in ipairs(n.children or {}) do visit(child) end
    end
  end
  for _, root in ipairs(tree.roots) do visit(root.entry or root) end
  for _, item in ipairs(candidates) do item.name_width = width + 2 end
  return items
end

-- 从调用点再问一次 Pyright，可以得到 statistics 等模块的 .py。预览和展开共享请求。
local function resolve_python(n, buf, done)
  if not n.parent or not n.symbol or n.client.name ~= 'pyright' or not n.symbol.uri:match('%.pyi$')
    or not n.sites[1] or n.checked or (n.builtin and n.builtin.module == 'builtins') then return done() end
  if n.resolving then return table.insert(n.resolving, done) end
  n.resolving = { done }
  local function finish(err, resolved)
    n.checked = not err
    if not err and type(resolved) == 'table' then
      local matches = vim.tbl_filter(function(sym)
        return sym.kind ~= vim.lsp.protocol.SymbolKind.Module and sym.name == n.symbol.name
          and sym.uri:match('%.py$') and python.definition(sym.uri, sym.selectionRange, sym.name, n.client.offset_encoding)
      end, resolved)
      if #matches == 1 then n.implementation, n.native = matches[1], nil end
    end
    local callbacks = n.resolving
    n.resolving = nil
    for _, cb in ipairs(callbacks) do cb() end
  end
  local sent = n.client:request('textDocument/prepareCallHierarchy', {
    textDocument = { uri = n.site_uri }, position = n.sites[1].start,
  }, finish, buf)
  if not sent then finish(true) end
end

local function refresh(tree, fallback)
  local p = tree.picker
  if not p or p.closed then return end
  local current = p:current()
  ui.refresh(p, current and (current.site and current or current.node) or fallback)
end

-- 小批量串行补查，避免函数很多时一次向 Pyright 发出大量请求。
-- 列表先显示，超过限额的项仍可在选中或展开时查询。
local function resolve_page(tree, parent)
  local queue, changed = {}, false
  for _, child in ipairs(parent.children) do
    if child.symbol.uri:match('%.pyi$') and not (child.builtin and child.builtin.module == 'builtins') then
      queue[#queue + 1] = child
      if #queue == 8 then break end
    end
  end
  local function step()
    if not tree.picker or tree.picker.closed or not parent.expanded then return end
    local child = table.remove(queue, 1)
    if not child then
      if changed then refresh(tree, parent) end
      return
    end
    resolve_python(child, tree.buf, function()
      changed = changed or child.implementation ~= nil
      step()
    end)
  end
  step()
end

-- 普通 Python 函数的下游也可能首次遇到内置函数，建好索引后原地刷新整层。
local function prepare_builtins(tree, parent)
  if not tree.source or tree.offered or not tree.picker or tree.picker.closed then return end
  for _, child in ipairs(parent.children) do
    if child.builtin and child.builtin.module == 'builtins' then
      tree.offered = true
      if not tree.source:ready() then
        tree.source:prepare(function(ready)
          if ready then refresh(tree, parent) end
        end)
      end
      break
    end
  end
end

local function preview(ctx, tree)
  local n = ctx.item.node
  if not tree.incoming and not ctx.item.site and (not n.implementation or ctx.item.file:match('%.pyi$')) then
    resolve_python(n, tree.buf, function()
      if n.implementation and not ctx.picker.closed and ctx.picker:current() == ctx.item then
        vim.schedule(function()
          if not ctx.picker.closed and ctx.picker:current() == ctx.item then ui.refresh(ctx.picker, n) end
        end)
      end
    end)
  end
  if ctx.item.entry and not ctx.item.preview then
    local origin = require('reading.cpython').items(tree.source, n.builtin, ctx.item.entry, true)[1]
    if not origin then
      n.native = nil
      vim.schedule(function() refresh(tree, n) end)
      return
    end
    ctx.item.preview = origin.preview
  end
  local previewers = require('snacks.picker.preview')
  if ctx.item.preview then
    ui.clear_match(ctx.win)
    previewers.preview(ctx)
    ctx.preview:wo({ number = false, relativenumber = false })
    local mark = ctx.item.preview.extmarks[1]
    api.nvim_win_set_cursor(ctx.win, { mark.row, mark.col })
  else
    -- 上一项可能只预览了函数片段，即使路径相同也必须重载完整文件。
    if ctx.prev and ctx.prev.preview then ctx.prev = nil end
    ui.preview(ctx)
    ctx.preview:wo({ number = true, scrolloff = 0 })
    if not (ctx.item.site or ctx.item.incoming) and api.nvim_win_get_cursor(ctx.win)[1] == ctx.item.pos[1] then
      api.nvim_win_call(ctx.win, function()
        vim.cmd('normal! zt')
        -- 保留紧贴定义的装饰器，便于区分重载声明和实现。
        local row = fn.line('.')
        if ctx.item.file:match('%.py$') and row > 1 and api.nvim_win_get_height(0) > 1
          and fn.getline(row - 1):match('^%s*@') then fn.winrestview({ topline = row - 1 }) end
      end)
    end
  end
end

-- 一个函数的多个重载可以返回相同的调用区间，同一行的不同列必须保留。
function M.children(n, result, incoming)
  local children, seen, stubs, targets = {}, {}, {}, {}
  for _, call in ipairs(result) do
    local child = incoming and call.from or call.to
    local uri = incoming and child.uri or (n.implementation or n.symbol).uri
    local next_node = node(n.client, child, n, uri, stubs)
    local edge = seen[next_node.key]
    if not edge then
      edge = { node = next_node, ranges = {} }
      seen[next_node.key] = edge
      children[#children + 1] = next_node
    end
    for _, range in ipairs(call.fromRanges or {}) do
      local a, b = range.start, range['end']
      local key = table.concat({ a.line, a.character, b.line, b.character }, ':')
      if not edge.ranges[key] then
        table.insert(edge.node.sites, range)
        edge.ranges[key] = true
        -- 同一处调用可能指向不同的类或多个重载，保留所有位置，不算成多次调用。
        if not incoming and n.client.name == 'pyright' then
          if targets[key] then targets[key].candidate, edge.node.candidate = true, true end
          targets[key] = edge.node
        end
      end
    end
  end
  return children
end

-- 位置来自 LSP 的 fromRanges，不能按行去重。同一行可能有两次调用。
function M.locations(n)
  if n.locations then return n.locations end
  local locations = vim.tbl_map(function(range) return { uri = n.site_uri, range = range } end, n.sites)
  local rows = {}
  for _, loc in ipairs(vim.lsp.util.locations_to_items(locations, n.client.offset_encoding)) do
    rows[#rows + 1] = {
      site = true, node = n, text = loc.text, line = loc.text, file = paths.normalize(loc.filename),
      pos = { loc.lnum, loc.col - 1 }, end_pos = { loc.end_lnum, loc.end_col - 1 },
    }
  end
  n.locations = rows
  return rows
end

local function expand(tree, n, picker)
  if n.cycle or n.loading or n.indexing then return end
  if n.children then
    if #n.children == 0 then return end
    local target = n.expanded and n.children[1] or n
    n.expanded = true
    return ui.refresh(picker, target)
  end
  n.loading, n.expanded, n.error = true, true, nil
  local function finish(children, cancelled)
    n.loading, n.children, n.error = false, children, not children and not cancelled
    if not children or #children == 0 then n.expanded = false end
    refresh(tree, n)
  end
  local function query()
    local method = tree.incoming and 'callHierarchy/incomingCalls' or 'callHierarchy/outgoingCalls'
    local function response(err, result)
      if err then return finish(nil, err == 'cancelled') end
      finish(M.children(n, result or {}, tree.incoming))
      if not tree.incoming and n.client.name == 'pyright' then
        resolve_page(tree, n)
        prepare_builtins(tree, n)
      elseif not tree.incoming and tree.runtime then
        if not tree.picker or tree.picker.closed then tree.retry = true; return end
        tree.runtime:populate(n.children, function(ok)
          if not ok then tree.retry = true end
          refresh(tree, n)
        end)
      end
    end
    if tree.lua_client then
      return require('reading.runtime.lua_calls').query(n.client, tree.buf, n.symbol, tree.incoming, response,
        function() return tree.picker and not tree.picker.closed and api.nvim_buf_is_valid(tree.buf) end)
    end
    local params = { item = n.implementation or n.symbol }
    local attached = clang_attached[n.client]
    local function receive(err, calls)
      -- 刚附加时 clangd 可能只返回当前文件的边。根节点只复查一次，避免缓存残缺的树。
      if err or n.parent or not attached then return response(err, calls) end
      vim.defer_fn(function()
        if not tree.picker or tree.picker.closed or not api.nvim_buf_is_valid(tree.buf) then
          return finish(nil, true)
        end
        local function checked(e, updated)
          if e or type(updated) ~= 'table' or #updated < #(calls or {}) then
            tree.retry = true
          else
            calls = updated
            if clang_attached[n.client] == attached then clang_attached[n.client] = nil end
          end
          response(nil, calls)
        end
        if not n.client:request(method, params, checked, tree.buf) then checked(true) end
      end, 250)
    end
    local sent = n.client:request(method, params, receive, tree.buf)
    if not sent then finish(nil) end
  end
  local function native_children(items)
    local children, by_name = {}, {}
    for i = 2, #items do
      local call = items[i]
      local child = by_name[call.name]
      if not child then
        child = { native = call, depth = n.depth + 1, parent = n, sites = {}, locations = {} }
        if call.runtime then
          local ancestor = n
          while ancestor do
            local parent = ancestor.native
            if parent and parent.file == call.file and vim.deep_equal(parent.pos, call.pos) then child.cycle = true end
            ancestor = ancestor.parent
          end
        else
          child.children = {}
        end
        children[#children + 1], by_name[call.name] = child, child
      end
      table.insert(child.sites, call.line)
      table.insert(child.locations, {
        node = child, site = true, file = items[1].file, pos = { call.line, call.col },
        text = call.text, line = call.code, end_pos = { call.line, call.col + #call.name },
      })
    end
    finish(children)
  end
  if tree.runtime then
    local function resolved_runtime()
      if not tree.picker or tree.picker.closed then return finish(nil, true) end
      if tree.incoming or not n.native then return query() end
      local ok, calls = pcall(tree.runtime.calls, tree.runtime, n.native)
      if ok then return native_children(calls) end
      finish(nil)
    end
    if n.parent or n.native then return resolved_runtime() end
    return tree.runtime:populate({ n }, resolved_runtime)
  end
  local function resolved()
    if not tree.source or n.implementation or not n.builtin or (tree.incoming and n.parent) then return query() end
    require('reading.cpython').load(tree.source, n.builtin, function(items, cancelled)
      -- 上游只替换定义预览，仍由 Pyright 查 Python 调用者和调用点。
      n.native = items and items[1]
      if tree.incoming then
        n.declined = cancelled
        return query()
      end
      if cancelled then return finish(nil, true) end
      if not items then return query() end
      native_children(items)
    end, tree.incoming)
  end
  if tree.incoming then return resolved() end
  resolve_python(n, tree.buf, resolved)
end

local function show(tree, picker)
  local function title() return tree.title .. (tree.project and ' · 項目內' or '') end
  local function reveal(p)
    if p.input:get() ~= '' then p.input:set(''); return true end
  end
  local function right(p, item)
    if not item or item.site then return end
    -- 清空搜索会让 Snacks 重新匹配并选中首行。先定位回原节点，
    -- 异步回复时仍保留用户在等待期间移到的新位置。
    local n = item.node
    if reveal(p) and (not n.children or #n.children == 0) then ui.refresh(p, n) end
    expand(tree, n, p)
  end
  local function left(p, item)
    if not item then return end
    reveal(p)
    local n = item.node
    if item.site or n.show_sites then n.show_sites = false
    elseif n.expanded then n.expanded = false
    else n = n.parent or n.alias_parent or n end
    ui.refresh(p, n)
  end
  local function sites(p, item)
    if not item then return end
    local n = item.node
    if #n.sites == 0 then return vim.notify('請選中帶 × 次數的調用') end
    reveal(p)
    local rows = M.locations(n)
    n.show_sites = not n.show_sites
    ui.refresh(p, n.show_sites and rows[1] or n)
  end
  local function scope(p)
    tree.project = not tree.project
    p.title = title()
    ui.refresh(p, tree.roots[1].entry or tree.roots[1])
  end
  local win = ui.keys({ ['<c-l>'] = 'expand_call', ['<c-h>'] = 'collapse_call',
    ['<Right>'] = 'expand_call', ['<Left>'] = 'collapse_call',
    ['<Tab>'] = 'call_sites', ['<c-g>'] = 'project_calls' })
  -- Ctrl+j/k 沿用 Snacks 的上下移动。输入框中保留 h/j/k/l 用于搜索。
  win.list = { keys = { ['<c-l>'] = 'expand_call', ['<c-h>'] = 'collapse_call',
    l = 'expand_call', h = 'collapse_call', ['<Tab>'] = 'call_sites', ['<c-g>'] = 'project_calls' } }
  local p = picker(nil, title(), {
    finder = function() return flatten(tree) end, format = M.format,
    preview = function(ctx) preview(ctx, tree) end,
    on_close = function(p)
      local item = p:current()
      tree.selected = item and (item.site and item or item.node)
      if tree.picker == p then tree.picker = nil end
    end,
    -- 跳转表属于窗口。复用其他分屏会让 Ctrl+o 回到那个窗口的旧位置。
    jump = { tagstack = true, reuse_win = false }, matcher = { sort_empty = false },
    actions = { expand_call = right, collapse_call = left, call_sites = sites, project_calls = scope },
    win = win,
    layout = ui.layout('Ctrl+h/l 層級  ·  Ctrl+j/k 選擇  ·  Tab 調用點  ·  Ctrl+g 項目'),
  })
  if p then
    tree.picker = p
    if tree.selected or tree.roots[1].entry then ui.refresh(p, tree.selected or tree.roots[1]) end
    if tree.choices then return end
    for _, n in ipairs(tree.roots) do
      if not n.ts_candidate and not n.children and not n.loading then expand(tree, n, p) end
    end
  end
end

-- clangd 的调用层级可能选中原型；宏上的 definition 又可能只指向宏本身。
-- 先用同一个符号 ID 核实本编译单元的实现，跨文件实现再查索引。
local function clang_root(buf, client, response, active, done)
  local symbol = response.result[1]
  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  local function finish(loc)
    if not active() then return end
    if loc and loc.uri and loc.range then
      response.result[1] = vim.tbl_extend('force', symbol, {
        uri = loc.uri, selectionRange = loc.range, range = loc.range,
      })
    else
      response.declaration = true
    end
    done()
  end
  local function same(a, b)
    return a and b and a.uri == b.uri and a.range and b.range and vim.deep_equal(a.range.start, b.range.start)
  end
  local sent = client:request('textDocument/symbolInfo', params, function(err, infos)
    if not active() then return end
    local info = not err and type(infos) == 'table' and infos[1]
    if not info or not info.id or info.id ~= symbol.data then return done() end
    if info.definitionRange then return finish(info.definitionRange) end
    local decl = info.declarationRange
    if not same(decl, { uri = symbol.uri, range = symbol.selectionRange }) then
      return done()
    end
    if fn.expand('<cword>') ~= symbol.name then return finish() end
    local requested = client:request('textDocument/definition', params, function(error, locations)
      local loc = not error and type(locations) == 'table' and #locations == 1 and locations[1]
      if not active() then return end
      if not loc or same(loc, decl) then return finish() end
      -- 同名包装宏的 definition 和 declaration 都指向宏，不能将宏行标为函数实现。
      local checked = client:request('textDocument/declaration', params, function(e, declarations)
        local target = not e and type(declarations) == 'table' and #declarations == 1 and declarations[1]
        finish(same(target, decl) and loc or nil)
      end, buf)
      if not checked then finish() end
    end, buf)
    if not requested then finish() end
  end, buf)
  if not sent then done() end
end

local function open(buf, title, active, picker, incoming, source, interpreter, runtime, lua_client)
  local function prepared(results)
    if not active() then return end
    local roots, keys = {}, { buf, title, api.nvim_buf_get_changedtick(buf), interpreter or '', source and source.version or '' }
    local alias_names, partial
    for id, response in pairs(results) do
      local client = vim.lsp.get_client_by_id(id)
      if client and type(response.result) == 'table' then
        partial = partial or response.partial
        local seen, stubs = {}, {}
        for i, symbol in ipairs(response.result) do
          local root = node(client, symbol, nil, nil, stubs)
          root.declaration = response.declaration and i == 1
          root.owner = response.owners and response.owners[i]
          root.ts_candidate = response.owners and i > 1
          local path = response.paths and response.paths[i]
          local key = attach_aliases(root, path)
          if not seen[key] then
            if root.entry then
              alias_names = alias_names or {}
              for _, hop in ipairs(path) do alias_names[hop.name] = true end
            end
            roots[#roots + 1] = root
            keys[#keys + 1] = id .. ':' .. key .. (root.declaration and ':decl' or '') .. (root.owner or '')
            seen[key] = true
          end
        end
      end
    end
    if #roots == 0 then return picker('lsp_definitions', '預覽定義', { include_current = true }) end
    if partial then title = title .. ' · 尚有未核實位置'; keys[#keys + 1] = title end
    local key = table.concat(keys, '|')
    local kind = incoming and 'in' or 'out'
    local tree = last[kind]
    if not tree or tree.retry or tree.key ~= key or vim.iter(tree.roots):any(function(n) return n.declined end) then
      local root = vim.fs.root(buf, '.git') or vim.fs.dirname(api.nvim_buf_get_name(buf))
      tree = { key = key, title = title, buf = buf, root = root, roots = roots, incoming = incoming,
        source = source, runtime = runtime, lua_client = lua_client, alias_names = alias_names }
      if #roots > 1 and roots[2].ts_candidate then
        tree.choices = not incoming
        tree.title = title .. ' · ' .. (#roots - 1) .. ' 個候選'
      elseif #roots > 1 and (alias_names or roots[1].client.name == 'pyright') then
        tree.choices = true
        tree.title = title .. ' · ' .. #roots .. ' 個候選'
        table.sort(roots, function(a, b)
          if a.symbol.uri ~= b.symbol.uri then return a.symbol.uri < b.symbol.uri end
          return a.symbol.selectionRange.start.line < b.symbol.selectionRange.start.line
        end)
      end
      last[kind] = tree
    end
    show(tree, picker)
  end
  if lua_client then return require('reading.runtime.lua_calls').prepare(lua_client, buf, prepared) end
  vim.lsp.buf_request_all(buf, 'textDocument/prepareCallHierarchy', function(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
  end, function(results)
    if not active() then return end
    for id, response in pairs(results) do
      local client = vim.lsp.get_client_by_id(id)
      local symbol = type(response.result) == 'table' and response.result[1]
      if client and client.name == 'ts_ls' and not response.err and symbol and #response.result == 1
        and symbol.kind == vim.lsp.protocol.SymbolKind.Method then
        return require('reading.typescript_calls').resolve(buf, client, response, active, function() prepared(results) end)
      end
      if client and client.name == 'clangd' and not response.err and symbol and #response.result == 1 then
        return clang_root(buf, client, response, active, function() prepared(results) end)
      end
      if client and client.name == 'pyright' and not response.err and symbol and #response.result == 1
        and symbol.kind == vim.lsp.protocol.SymbolKind.Method and symbol.uri:match('%.py$')
        and symbol.name == fn.expand('<cword>') then
        return python.methods(buf, client, symbol, active, function(items)
          response.result = items
          prepared(results)
        end)
      end
      if client and client.name == 'pyright' and not response.err
        and (not symbol or symbol.kind == vim.lsp.protocol.SymbolKind.Module) then
        local name = symbol and symbol.name or fn.expand('<cword>')
        if name == '' then return prepared(results) end
        return python.recover(buf, client, name, active, function(symbols, paths)
          response.result, response.paths = symbols, paths
          prepared(results)
        end)
      end
    end
    prepared(results)
  end)
end

function M.open(buf, title, active, picker, incoming)
  local adapters = { lua_ls = 'lua', clangd = 'libc', ts_ls = 'node' }
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    local kind = adapters[client.name]
    if kind then
      return require('reading.runtime').detect(buf, client, kind, function(rt)
        if not active() then return end
        local label = rt and title .. ' · ' .. rt.label or title
        local fallback = kind == 'lua' and #vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/prepareCallHierarchy' }) == 0
        open(buf, label, active, picker, incoming, nil, rt and rt.env.key, rt, fallback and client or nil)
      end)
    end
  end
  local client = vim.lsp.get_clients({ bufnr = buf, name = 'pyright' })[1]
  if not client then return open(buf, title, active, picker, incoming) end
  -- 每次重新打开都按源文件的环境解析，旧窗口及异步请求继续使用原来的索引。
  require('reading.cpython.source').for_buffer(buf, client, function(source, interpreter)
    if not active() then return end
    local version = source and ('CPython ' .. source.version) or 'CPython 版本未確認'
    open(buf, title .. ' · ' .. version, active, picker, incoming, source, interpreter)
  end)
end

return M
