-- 阅读功能只在按键时启动。预览由 Snacks 接管，Esc 一次返回原处。
local M = {}
local api, fn = vim.api, vim.fn

local function picker(source, title, options)
  local opts = options or {}
  opts.title = title
  opts.auto_confirm = false
  opts.win = { input = { keys = { ['<Esc>'] = { 'cancel', mode = { 'n', 'i' } } } } }
  if source == 'lsp_definitions' then
    -- 从远离光标的一侧展开。单个结果也先看，回车才跳。
    local top = fn.screenrow() > vim.o.lines / 2
    opts.layout = { layout = {
      box = 'vertical', backdrop = false, width = 0, height = 0.46,
      row = top and 0 or -1, border = top and 'bottom' or 'top',
      { win = 'input', height = 1, border = 'none' },
      { win = 'list', height = 1, border = 'none' },
      { win = 'preview', title = ' {preview}   ↵ 进入 · Esc 返回 ', border = 'top' },
    } }
  end
  return Snacks.picker.pick(source, opts)
end

-- 单文件可能位于家目录或公共临时目录，避免从这些目录递归索引。
local function project_dir(buf, markers)
  local function usable(path)
    return path and path ~= '' and path ~= '/' and path ~= fn.expand('~')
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
      settings = { Lua = { workspace = { checkThirdParty = 'Disable' }, runtime = { version = 'LuaJIT' } } },
    }
  elseif vim.tbl_contains({ 'typescript', 'typescriptreact', 'javascript', 'javascriptreact' }, ft) then
    fallback = 'node/node_modules/.bin/typescript-language-server'
    markers = { 'tsconfig.json', 'jsconfig.json', 'package.json', '.git' }
    config = { name = 'ts_ls', cmd = { 'typescript-language-server', '--stdio' } }
  elseif ft == 'c' or ft == 'cpp' then
    markers = { 'compile_commands.json', 'compile_flags.txt', '.clangd', '.git' }
    config = { name = 'clangd', cmd = { 'clangd', '-j=1', '--background-index=0' } }
  else
    return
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
  if vim.bo[buf].buftype ~= '' or vim.bo[buf].filetype == 'bigfile' then
    return vim.notify('请在普通代码文件中查阅')
  end
  request = request + 1
  local token = request
  local client = vim.lsp.get_clients({ bufnr = buf, _uninitialized = true })[1]
  local id = client and client.id or start_server(buf)
  local function open(remaining)
    if request ~= token or api.nvim_get_current_win() ~= win or api.nvim_get_current_buf() ~= buf
      or not vim.deep_equal(pos, api.nvim_win_get_cursor(win)) or fn.mode() ~= 'n' then return end
    if #vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/' .. method }) > 0 then
      return picker(source, title)
    end
    local starting = id and vim.lsp.get_client_by_id(id)
    if starting and not starting.initialized and remaining > 0 then
      if remaining == 100 then vim.notify('正在启动 ' .. starting.name .. '…') end
      return vim.defer_fn(function() open(remaining - 1) end, 80)
    end
    if source == 'lsp_symbols' then return picker('treesitter', '文件大纲 · 语法树') end
    if fn.expand('<cword>') == '' then return vim.notify('请把光标移到标识符上') end
    local root = project_dir(buf, { '.git' })
    picker('grep_word', '无语言支持 · 搜索同名文本', {
      cwd = root, buffers = not root,
      args = { '--word-regexp', '--threads=1' },
    })
  end
  return open(100)
end

-- 取光标所在的函数、方法和类型，内层在前。仅在按键或开启标题时遍历父节点。
function M.scopes()
  local result = {}
  local ok, node = pcall(vim.treesitter.get_node)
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

local function heading()
  if vim.w.read_winbar == nil then return end
  local parts = {}
  if vim.bo.buftype == '' then
    for _, node in ipairs(M.scopes()) do
      local row = node:start() + 1
      table.insert(parts, 1, ('%d  %s'):format(row, vim.trim(fn.getline(row))))
      if #parts == 2 then break end
    end
  end
  local text = #parts > 0 and table.concat(parts, '   ›   ') or fn.expand('%:t')
  vim.wo[0][0].winbar = ' %<' .. text:gsub('%%', '%%%%')
end

local function toggle_heading()
  if vim.w.read_winbar ~= nil then
    vim.wo[0][0].winbar = vim.w.read_winbar
    vim.w.read_winbar = nil
  else
    vim.w.read_winbar = vim.wo[0][0].winbar
    heading()
  end
end

function M.setup()
  local bookmarks = require('reading.bookmarks')
  api.nvim_create_autocmd({ 'CursorMoved', 'BufWinEnter', 'WinEnter' }, {
    group = api.nvim_create_augroup('ReadingHeading', { clear = true }),
    callback = heading,
  })
  local function map(key, desc, action, visual)
    vim.keymap.set(visual and { 'n', 'x' } or 'n', '<Leader>r' .. key, action, { desc = desc })
  end
  local function lookup(key, title, source, method)
    map(key, title, function() navigate(source, title, method) end)
  end
  lookup('d', '预览定义', 'lsp_definitions', 'definition')
  lookup('f', '查找引用', 'lsp_references', 'references')
  lookup('s', '文件大纲', 'lsp_symbols', 'documentSymbol')
  lookup('i', '谁调用它', 'lsp_incoming_calls', 'prepareCallHierarchy')
  lookup('o', '它调用谁', 'lsp_outgoing_calls', 'prepareCallHierarchy')
  map('j', '跳转历史', function() picker('jumps', '跳转历史') end)
  map('h', '切换顶部函数名', toggle_heading)
  map('m', '添加或编辑书签', bookmarks.edit)
  map('b', '项目书签', function() bookmarks.list(picker) end)
  map('t', '翻译注释或选区', function() require('reading.notes').show('translate') end, true)
  map('v', '翻译本屏注释', function() require('reading.notes').show('screen') end)
  map('e', '解释函数或选区', function() require('reading.notes').show('explain') end, true)
  map('c', '清除本页译注并停止请求', function() require('reading.notes').clear(0) end)
end

return M
