-- 阅读导航按键触发，停留时仅使用已连接的语言服务。
local M = {}
local api, fn = vim.api, vim.fn
local outgoing = require('reading.outgoing')
local paths = require('reading.paths')

local function picker(source, title, options)
  local opts = options or {}
  opts.title = title
  opts.auto_confirm = false
  opts.win = vim.tbl_deep_extend('force', opts.win or {}, {
    input = { keys = { ['<Esc>'] = { 'cancel', mode = { 'n', 'i' } } } },
  })
  return Snacks.picker.pick(source, opts)
end

-- 单文件可能位于家目录或公共临时目录，避免从这些目录递归索引。
local function project_dir(buf, markers)
  local function usable(path)
    return not paths.boundary(path)
      and path ~= '/tmp' and path ~= '/var/tmp' and path ~= vim.env.TMPDIR
  end
  local root = vim.fs.root(buf, { markers })
  if usable(root) then return root end
  local parent = vim.fs.dirname(api.nvim_buf_get_name(buf))
  if usable(parent) then return parent end
end

-- 沿用 Pyright 的查找顺序。仅对主动查阅的缓冲区启动其他语言服务。
local function start_server(buf)
  local ft = vim.bo[buf].filetype
  local config, markers, fallback
  if ft == 'lua' then
    local cache = fn.stdpath('cache') .. '/lua_ls'
    fallback = 'lua-ls/bin/lua-language-server'
    markers = { '.luarc.json', '.luarc.jsonc', 'init.lua', '.git' }
    config = {
      name = 'lua_ls', cmd = { 'lua-language-server', '--logpath=' .. cache, '--metapath=' .. cache .. '/meta' },
      settings = { Lua = { workspace = { checkThirdParty = 'Disable' }, runtime = { version = 'LuaJIT' },
        hint = { enable = true, setType = true, paramName = 'All', arrayIndex = 'Disable' } } },
    }
  elseif vim.tbl_contains({ 'typescript', 'typescriptreact', 'javascript', 'javascriptreact' }, ft) then
    fallback = 'node/node_modules/.bin/typescript-language-server'
    markers = { 'tsconfig.json', 'jsconfig.json', 'package.json', '.git' }
    config = { name = 'ts_ls', cmd = { 'typescript-language-server', '--stdio' },
      init_options = { preferences = {
        includeInlayParameterNameHints = 'all', includeInlayVariableTypeHints = true,
        includeInlayFunctionLikeReturnTypeHints = true, includeInlayFunctionParameterTypeHints = true,
      } },
    }
  elseif ft == 'c' or ft == 'cpp' then
    markers = { 'compile_commands.json', 'compile_flags.txt', '.clangd', '.git' }
    config = { name = 'clangd', cmd = { 'clangd', '-j=1', '--background-index=0' } }
  else
    return
  end
  if ft == 'lua' and fn.has('win32') == 1 and fn.executable(config.cmd[1]) == 0 then
    local pattern = '~/.vscode/extensions/sumneko.lua-*-win32-' .. jit.arch .. '/server/bin/lua-language-server.exe'
    local servers = fn.glob(pattern, false, true)
    if #servers > 0 then config.cmd[1] = servers[#servers] end
  end
  if fn.executable(config.cmd[1]) == 0 and fallback then
    config.cmd[1] = fn.expand('~/.emacs.d/tools/' .. fallback)
  end
  if fn.executable(config.cmd[1]) == 0 then return end
  config.root_dir = project_dir(buf, markers)
  if not config.root_dir then return end
  config.handlers = { ['textDocument/publishDiagnostics'] = function() end }
  return vim.lsp.start(config, { bufnr = buf })
end

local request = 0
local function navigate(source, title, method)
  local buf, win = api.nvim_get_current_buf(), api.nvim_get_current_win()
  local pos = api.nvim_win_get_cursor(win)
  if method == 'prepareCallHierarchy' then
    local symbol = fn.expand('<cword>')
    if symbol ~= '' then title = title .. ': ' .. symbol end
  end
  if vim.bo[buf].buftype ~= '' or vim.bo[buf].filetype == 'bigfile' then
    return vim.notify('請在普通代碼文件中查閱')
  end
  request = request + 1
  local token = request
  local client = vim.lsp.get_clients({ bufnr = buf, _uninitialized = true })[1]
  local id = client and client.id or start_server(buf)
  local tick = api.nvim_buf_get_changedtick(buf)
  -- 冷启动期间允许继续读代码。开关属于文件或窗口，查询结果才需要锁定原光标。
  local toggle = source == 'follow' or method == 'inlayHint'
  local function active()
    return request == token and api.nvim_get_current_win() == win and api.nvim_get_current_buf() == buf
      and fn.mode() == 'n' and (toggle or
        (api.nvim_buf_get_changedtick(buf) == tick and vim.deep_equal(pos, api.nvim_win_get_cursor(win))))
  end
  local function open(remaining)
    if not active() then return end
    local clients = vim.lsp.get_clients({ bufnr = buf, method = method:find('/') and method or 'textDocument/' .. method })
    if #clients == 0 and method == 'prepareCallHierarchy' and vim.bo[buf].filetype == 'lua' then
      clients = vim.lsp.get_clients({ bufnr = buf, name = 'lua_ls', method = 'textDocument/definition' })
    end
    if method == 'inlayHint' and #clients == 0 and vim.bo[buf].filetype == 'python' then
      clients = vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/signatureHelp' })
    end
    if #clients > 0 then
      if type(source) == 'function' then
        return source(buf, clients[1])
      elseif method == 'prepareCallHierarchy' then
        return outgoing.open(buf, title, active, picker, source == 'lsp_incoming_calls')
      elseif method == 'references' then
        return require('reading.references').open(buf, clients, active, picker)
      elseif method == 'hover' then
        return require('reading.docs').open(buf, clients[1], active, source == 'follow')
      elseif method == 'workspace/symbol' then
        return picker(source, title, { live = true })
      end
      return picker(source, title)
    end
    local starting = id and vim.lsp.get_client_by_id(id)
    if starting and not starting.initialized and remaining > 0 then
      if remaining == 100 then vim.notify('正在啓動 ' .. starting.name .. '…') end
      return vim.defer_fn(function() open(remaining - 1) end, 80)
    end
    if type(source) == 'function' then return vim.notify('當前語言服務不支持' .. title) end
    if source == 'lsp_symbols' then return picker('treesitter', '文件大綱 · 語法樹') end
    if method == 'workspace/symbol' then return vim.notify('當前語言服務不支持項目符號搜索，可用空格 g 搜索文本') end
    if method == 'hover' then return vim.notify('當前語言服務未提供快速文檔') end
    if fn.expand('<cword>') == '' then return vim.notify('請把光標移到標識符上') end
    local root = project_dir(buf, { '.git' })
    picker('grep_word', '無語言支持 · 搜索同名文本', {
      cwd = root, buffers = not root,
      args = { '--word-regexp', '--threads=1' },
    })
  end
  return open(100)
end

-- 从语法节点向外找函数、方法和类型，内层在前。
function M.scopes(opts)
  local result = {}
  local ok, node = pcall(vim.treesitter.get_node, opts)
  if not ok then return result end
  while node do
    local kind = node:type()
    if kind:match('function_definition$') or kind:match('function_declaration$')
      or kind:match('method_definition$') or kind:match('method_declaration$')
      or kind == 'class_definition' or kind == 'class_declaration' or kind == 'arrow_function'
      or kind == 'function_expression' or kind == 'function_item' or kind == 'struct_item' then
      result[#result + 1] = node
    end
    node = node:parent()
  end
  return result
end

local function heading_colors()
  local dark = vim.o.background == 'dark'
  local function color(name, night, day, bold)
    api.nvim_set_hl(0, 'ReadingScope' .. name, {
      bg = dark and '#232938' or '#e9eff8', fg = dark and night or day, bold = bold,
    })
  end
  color('Line', '#97a8c5', '#506584')
  color('Keyword', '#c8afff', '#7136a8')
  color('Type', '#f6d18a', '#86530b', true)
  color('Function', '#72e2ee', '#006877', true)
  color('Signature', '#d4dded', '#303f5b')
end

local function span(group, text)
  return '%#ReadingScope' .. group .. '#' .. text:gsub('%%', '%%%%')
end

function M.declaration_name(node)
  local name = node:field('name')[1]
  if name then return name end
  -- JS 箭头函数的名字在外层赋值处，C 的标识符在多层 declarator 内。
  if node:type() == 'arrow_function' or node:type() == 'function_expression' then
    local parent = node:parent()
    return parent and parent:field('name')[1]
  end
  local decl = node:field('declarator')[1]
  while decl do
    local inner = decl:field('declarator')[1]
    if not inner then return decl end
    decl = inner
  end
end

-- 按语法树给出的字节范围拆分声明，窄窗口优先保留名字。
local function declaration(node)
  local row = node:start()
  local line = fn.getline(row + 1)
  local number = (row + 1) .. '  '
  local width = #number + fn.strdisplaywidth(vim.trim(line))
  local pos = span('Line', number)
  local kind = node:type()
  local group = (kind:match('^class') or kind == 'struct_item') and 'Type' or 'Function'
  local name = M.declaration_name(node)
  local first, col, last, stop
  if name then first, col, last, stop = name:range() end
  if first ~= row or last ~= row then
    local text = span(group, vim.trim(line))
    return { full = pos .. text, short = text, width = width }
  end
  local label = span(group, line:sub(col + 1, stop))
  local prefix = span('Keyword', line:sub(1, col):gsub('^%s+', ''))
  local rest = span('Signature', line:sub(stop + 1):gsub('%s+$', ''))
  return { full = pos .. prefix .. label .. rest, short = label, width = width }
end

local documents = { markdown = true, text = true, tex = true, plaintex = true, typst = true }

local function heading()
  local wo, ft = vim.wo[0][0], vim.bo.filetype
  local ours = vim.startswith(wo.winbar, '%#ReadingScopeLine#')
  -- 分屏会继承 winbar。只清理自己画的标题，保留文档侧栏和插件的标题。
  if wo.winbar ~= '' and not ours then return end
  if vim.w.read_heading == false or vim.bo.buftype ~= '' or wo.previewwindow
    or api.nvim_win_get_config(0).relative ~= '' or ft == 'bigfile'
    or (vim.w.read_heading == nil and (ft == '' or documents[ft])) then
    if ours then wo.winbar = '' end
    return
  end
  local parts, width = {}, 2
  for _, node in ipairs(M.scopes()) do
    local part = declaration(node)
    width = width + part.width + (#parts > 0 and 5 or 0)
    table.insert(parts, 1, part)
    if #parts == 2 then break end
  end
  local compact = width > api.nvim_win_get_width(0)
  local bar = span('Line', '  ') .. '%<'
  if #parts == 0 then bar = bar .. span('Signature', fn.expand('%:t')) end
  for i, part in ipairs(parts) do
    if i > 1 then bar = bar .. span('Line', '  ›  ') end
    bar = bar .. (compact and part.short or part.full)
  end
  bar = bar .. '%='
  if wo.winbar ~= bar then wo.winbar = bar end
end

local function toggle_heading()
  vim.w.read_heading = not vim.startswith(vim.wo[0][0].winbar, '%#ReadingScopeLine#')
  heading()
end

function M.setup()
  local bookmarks = require('reading.bookmarks')
  local history = require('reading.history')
  local highlights = require('reading.highlights')
  history.setup()
  highlights.setup(navigate)
  local group = api.nvim_create_augroup('ReadingHeading', { clear = true })
  heading_colors()
  api.nvim_create_autocmd('ColorScheme', { group = group, callback = heading_colors })
  api.nvim_create_autocmd({ 'CursorMoved', 'BufWinEnter', 'FileType', 'WinEnter', 'WinResized' }, {
    group = group,
    callback = heading,
  })
  local function map(key, desc, action, visual)
    vim.keymap.set(visual and { 'n', 'x' } or 'n', '<Leader>r' .. key, action, { desc = desc })
  end
  local function lookup(key, title, source, method)
    map(key, title, function() navigate(source, title, method) end)
  end
  lookup('f', '查找引用', 'lsp_references', 'references')
  lookup('s', '文件大綱', 'lsp_symbols', 'documentSymbol')
  lookup('w', '項目符號', 'lsp_workspace_symbols', 'workspace/symbol')
  lookup('k', '中文快速文檔', 'documentation', 'hover')
  map('p', '開關跟隨文檔', function()
    if not require('reading.docs').close_panel() then navigate('follow', '跟隨文檔', 'hover') end
  end)
  lookup('i', '誰調用它', 'lsp_incoming_calls', 'prepareCallHierarchy')
  lookup('o', '它調用誰', 'lsp_outgoing_calls', 'prepareCallHierarchy')
  map('l', '切換讀寫高亮', highlights.toggle)
  map('u', '值從哪來', function() require('reading.flow').open(picker, true) end)
  map('d', '值到哪去', function() require('reading.flow').open(picker, false) end)
  map('n', '參數名與推斷類型', function()
    navigate(require('reading.hints').toggle, '參數和類型提示', 'inlayHint')
  end)
  map('j', '閱讀與跳轉歷史', function() history.list(picker) end)
  map('h', '切換頂部函數名', toggle_heading)
  map('m', '添加或編輯書籤', bookmarks.edit)
  map('b', '項目書籤', function() bookmarks.list(picker) end)
  map('t', '翻譯註釋或選區', function() require('reading.notes').show('translate') end, true)
  map('v', '翻譯本屏註釋', function() require('reading.notes').show('screen') end)
  map('e', '解釋函數或選區', function() require('reading.notes').show('explain') end, true)
  map('r', '重做這條翻譯或解釋', function() require('reading.notes').show('redo') end)
  map('c', '清除本頁譯註並停止請求', function() require('reading.notes').clear(0) end)
end

return M
