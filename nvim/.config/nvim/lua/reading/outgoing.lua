-- 双向调用树。只展开用户选中的一层，调用点属于边，定义属于节点。
local M = {}
local fn, api = vim.fn, vim.api
local ui = require('reading.ui')
local last = {}
api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI', 'BufWritePost', 'FileChangedShellPost' }, {
  group = api.nvim_create_augroup('ReadingCallTree', { clear = true }),
  callback = function(ev)
    if vim.bo[ev.buf].buftype == '' and api.nvim_buf_get_name(ev.buf) ~= '' then last = {} end
  end,
})

local function identity(item)
  local pos = item.selectionRange.start
  return table.concat({ item.uri, pos.line, pos.character }, ':')
end

local function node(client, symbol, parent, sites, site_uri)
  local n = {
    client = client, symbol = symbol, key = identity(symbol), parent = parent,
    depth = parent and parent.depth + 1 or 0, sites = sites or {}, site_uri = site_uri,
  }
  local ancestor = parent
  while ancestor do
    if n.key == ancestor.key then n.cycle = true; break end
    ancestor = ancestor.parent
  end
  return n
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
  local arrow = n.loading and '…' or n.cycle and '↻' or n.expanded and '▾'
    or (n.children and #n.children == 0) and '·' or '▸'
  local prefix = item.origin and (file:match('%.pyi$') and '声明' or '定义') or '  '
  local width = math.min(21, math.floor(vim.o.columns / 5))
  local gap = string.rep(' ', math.max(1, width - fn.strdisplaywidth(pad .. item.name)))
  local count = n.sites and #n.sites or 0
  local detail = item.note or (item.origin and fn.fnamemodify(item.file, ':h:~:.') or '')
  if n.cycle then detail = '递归' elseif n.error then detail = '查询失败，可重试' end
  return {
    { prefix .. pad .. (item.origin and ' ' or '↳ ') .. arrow .. ' ', item.origin and 'DiagnosticOk' or 'Comment' },
    { item.name .. gap, 'Function' },
    { file .. ':' .. item.pos[1], item.origin and 'DiagnosticInfo' or 'SnacksPickerFile' },
    { count > 0 and ('  ×%d'):format(count) or '', 'DiagnosticHint' },
    { detail ~= '.' and '  ' .. detail or '', 'Comment' },
  }
end

local function location(n)
  if n.native then return vim.tbl_extend('force', {}, n.native) end
  local lsp = require('snacks.picker.source.lsp')
  local item = lsp.results_to_items(n.client, { n.symbol })[1]
  item.text = item.name .. ' ' .. fn.fnamemodify(item.file, ':t')
  local buf = fn.bufnr(item.file)
  if buf > 0 and api.nvim_buf_is_loaded(buf) then item.buf = buf end
  return item
end

local function flatten(tree)
  local items = {}
  local function visit(n)
    local item = location(n)
    if tree.project and n.parent and not ui.inside(item.file, tree.root) then return end
    item.node, item.origin = n, not n.parent
    if n.parent and tree.incoming and not n.native and #n.sites > 0 then
      item.incoming = true
      -- 像原来的 ri 一样直接定位调用行，展开时仍使用调用者的函数定义。
      require('snacks.picker.source.lsp').add_loc(item, { uri = n.site_uri, range = n.sites[1] }, n.client)
    end
    items[#items + 1] = item
    if n.show_sites then
      for _, site in ipairs(n.locations or {}) do items[#items + 1] = site end
    end
    if n.expanded then
      for _, child in ipairs(n.children or {}) do visit(child) end
    end
  end
  for _, root in ipairs(tree.roots) do visit(root) end
  return items
end

local function preview(ctx)
  local previewers = require('snacks.picker.preview')
  if ctx.item.preview then
    ui.clear_match(ctx.win)
    previewers.preview(ctx)
    ctx.preview:wo({ number = false, relativenumber = false })
    local mark = ctx.item.preview.extmarks[1]
    api.nvim_win_set_cursor(ctx.win, { mark.row, mark.col })
  else
    ui.preview(ctx)
    ctx.preview:wo({ number = true, scrolloff = 0 })
    if not (ctx.item.site or ctx.item.incoming) and api.nvim_win_get_cursor(ctx.win)[1] == ctx.item.pos[1] then
      api.nvim_win_call(ctx.win, function() vim.cmd('normal! zt') end)
    end
  end
end

-- 位置来自 LSP 的 fromRanges，不能按行去重。同一行可能有两次调用。
function M.locations(n)
  if n.locations then return n.locations end
  local locations = vim.tbl_map(function(range) return { uri = n.site_uri, range = range } end, n.sites)
  local rows = {}
  for _, loc in ipairs(vim.lsp.util.locations_to_items(locations, n.client.offset_encoding)) do
    rows[#rows + 1] = {
      site = true, node = n, text = loc.text, line = loc.text, file = loc.filename,
      pos = { loc.lnum, loc.col - 1 }, end_pos = { loc.end_lnum, loc.end_col - 1 },
    }
  end
  n.locations = rows
  return rows
end

local function expand(tree, n, picker)
  if n.cycle or n.loading then return end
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
    if not picker.closed then
      local current = picker:current()
      ui.refresh(picker, current and (current.site and current or current.node) or n)
    end
  end
  local function query()
    local method = tree.incoming and 'callHierarchy/incomingCalls' or 'callHierarchy/outgoingCalls'
    local sent = n.client:request(method, { item = n.symbol }, function(err, result)
      if err then return finish(nil) end
      local children = {}
      for _, call in ipairs(result or {}) do
        local child = tree.incoming and call.from or call.to
        children[#children + 1] = node(n.client, child, n, call.fromRanges, tree.incoming and child.uri or n.symbol.uri)
      end
      finish(children)
    end, tree.buf)
    if not sent then finish(nil) end
  end
  local cp = not tree.incoming and n.client.name == 'pyright' and require('reading.cpython')
  local entry = cp and cp.resolve(n.symbol)
  if entry then
    return cp.load(entry, function(items)
      if not items then return finish(nil, true) end
      n.native = items[1]
      local children = {}
      for i = 2, #items do
        local call = items[i]
        local child = { native = call, depth = n.depth + 1, parent = n, children = {}, sites = { call.line } }
        child.locations = { {
          node = child, site = true, file = items[1].file, pos = { call.line, call.col },
          text = call.text, line = call.code, end_pos = { call.line, call.col + #call.name },
        } }
        children[#children + 1] = child
      end
      finish(children)
    end)
  end
  -- Pyright 的下游项有时指向 .pyi，从实际调用点再解析一次可获得 .py 实现。
  if not tree.incoming and n.parent and n.symbol.uri:match('%.pyi$') and n.sites[1] then
    local sent = n.client:request('textDocument/prepareCallHierarchy', {
      textDocument = { uri = n.site_uri }, position = n.sites[1].start,
    }, function(_, resolved)
      if resolved and #resolved == 1 and resolved[1].name == n.symbol.name then n.symbol = resolved[1] end
      query()
    end, tree.buf)
    if sent then return end
  end
  query()
end

local function show(tree, picker)
  local function title() return tree.title .. (tree.project and ' · 项目内' or '') end
  local function reveal(p)
    if p.input:get() ~= '' then p.input:set('') end
  end
  local function right(p, item)
    if not item or item.site then return end
    reveal(p)
    expand(tree, item.node, p)
  end
  local function left(p, item)
    if not item then return end
    reveal(p)
    local n = item.node
    if item.site or n.show_sites then n.show_sites = false
    elseif n.expanded then n.expanded = false
    elseif n.parent then n = n.parent end
    ui.refresh(p, n)
  end
  local function sites(p, item)
    if not item then return end
    local n = item.node
    if #n.sites == 0 then return vim.notify('请选中带 × 次数的调用') end
    reveal(p)
    local rows = M.locations(n)
    n.show_sites = not n.show_sites
    ui.refresh(p, n.show_sites and rows[1] or n)
  end
  local function scope(p)
    tree.project = not tree.project
    p.title = title()
    ui.refresh(p, tree.roots[1])
  end
  local win = ui.keys({ ['<c-l>'] = 'expand_call', ['<c-h>'] = 'collapse_call',
    ['<Right>'] = 'expand_call', ['<Left>'] = 'collapse_call',
    ['<Tab>'] = 'call_sites', ['<c-g>'] = 'project_calls' })
  -- Ctrl+j/k 沿用 Snacks 的上下移动。输入框中保留 h/j/k/l 用于搜索。
  win.list = { keys = { ['<c-l>'] = 'expand_call', ['<c-h>'] = 'collapse_call',
    l = 'expand_call', h = 'collapse_call', ['<Tab>'] = 'call_sites', ['<c-g>'] = 'project_calls' } }
  local p = picker(nil, title(), {
    finder = function() return flatten(tree) end, format = M.format, preview = preview,
    on_close = function(p)
      local item = p:current()
      tree.selected = item and (item.site and item or item.node)
    end,
    jump = { tagstack = true, reuse_win = true }, matcher = { sort_empty = false },
    actions = { expand_call = right, collapse_call = left, call_sites = sites, project_calls = scope },
    win = win,
    layout = ui.layout('Ctrl+h/l 层级  ·  Ctrl+j/k 选择  ·  Tab 调用点  ·  Ctrl+g 项目'),
  })
  if p then
    if tree.selected then ui.refresh(p, tree.selected) end
    for _, n in ipairs(tree.roots) do
      if not n.children and not n.loading then expand(tree, n, p) end
    end
  end
end

function M.open(buf, title, active, picker, incoming)
  vim.lsp.buf_request_all(buf, 'textDocument/prepareCallHierarchy', function(client)
    return vim.lsp.util.make_position_params(0, client.offset_encoding)
  end, function(results)
    if not active() then return end
    local roots, keys = {}, { buf, api.nvim_buf_get_changedtick(buf) }
    for id, response in pairs(results) do
      local client = vim.lsp.get_client_by_id(id)
      if client and type(response.result) == 'table' then
        for _, symbol in ipairs(response.result) do
          local root = node(client, symbol)
          roots[#roots + 1] = root
          keys[#keys + 1] = id .. ':' .. root.key
        end
      end
    end
    if #roots == 0 then return picker('lsp_definitions', '预览定义', { include_current = true }) end
    local key = table.concat(keys, '|')
    local kind = incoming and 'in' or 'out'
    local tree = last[kind]
    if not tree or tree.key ~= key then
      local root = vim.fs.root(buf, '.git') or vim.fs.dirname(api.nvim_buf_get_name(buf))
      tree = { key = key, title = title, buf = buf, root = root, roots = roots, incoming = incoming }
      last[kind] = tree
    end
    show(tree, picker)
  end)
end

return M
