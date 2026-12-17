-- 原生 inlayHint 优先。Pyright 使用可视行的签名和 hover，逐条查询，离开或编辑即失效。
local M = {}
local api, fn = vim.api, vim.fn
local ns = api.nvim_create_namespace('reading.hints')
local sessions = {}

local function colors()
  local dark = vim.o.background == 'dark'
  api.nvim_set_hl(0, 'ReadingHint', {
    fg = dark and '#b6c7e4' or '#425a77', bg = dark and '#283347' or '#e2ebf5',
  })
end
colors()
local group = api.nvim_create_augroup('ReadingHintStyle', { clear = true })
api.nvim_create_autocmd('ColorScheme', { group = group, callback = colors })

-- 原生提示固定用 LspInlayHint，只在开启提示的代码窗口提高对比度。
local function highlight()
  local hl = vim.opt_local.winhighlight:get()
  if vim.b.reading_inlay and not hl.LspInlayHint then
    vim.opt_local.winhighlight:append({ LspInlayHint = 'ReadingHint' })
  elseif not vim.b.reading_inlay and hl.LspInlayHint == 'ReadingHint' then
    vim.opt_local.winhighlight:remove('LspInlayHint')
  end
end
api.nvim_create_autocmd({ 'BufWinEnter', 'WinEnter' }, { group = group, callback = highlight })

local function label(buf, row, col, text)
  api.nvim_buf_set_extmark(buf, ns, row, col, {
    virt_text = { { text, 'ReadingHint' } }, virt_text_pos = 'inline',
    right_gravity = false, priority = 105,
  })
end

local function parameter(sig, param)
  local text = param.label
  if type(text) == 'table' then
    -- LSP 的 ParameterInformation.label 元组固定使用 UTF-16。
    local a = vim.str_byteindex(sig.label, 'utf-16', text[1], false)
    local b = vim.str_byteindex(sig.label, 'utf-16', text[2], false)
    text = sig.label:sub(a + 1, b)
  end
  return text:match('^%s*([%a_][%w_]*)%s*[:=]') or text:match('^([%a_][%w_]*)$')
end

local function arguments(buf, args, result)
  local sig = result.signatures and result.signatures[(result.activeSignature or 0) + 1]
  if not sig or not sig.parameters then return end
  for i, arg in ipairs(args) do
    local param = sig.parameters[i]
    if not param then break end
    local name = parameter(sig, param)
    if name and name ~= arg.text and name ~= 'self' and name ~= 'cls' then
      label(buf, arg.row, arg.col, name .. ': ')
    end
  end
end

function M.type_name(result)
  local contents = result.contents
  local text = type(contents) == 'table' and contents.value or contents
  if type(text) ~= 'string' then return end
  local ty = text:match('%(variable%)%s+[^:\n]+:%s*([^\n]+)') or text:match('%(constant%)%s+[^:\n]+:%s*([^\n]+)')
  if not ty or #ty > 42 or ty:find('Unknown', 1, true) or ty == 'Any' then return end
  return vim.trim(ty)
end

local function collect(state)
  local buf = state.buf
  local first, last = fn.line('w0') - 1, fn.line('w$')
  local tree = state.parser:parse({ first, last })[1]
  if not tree then return {} end
  local queue = {}
  for id, node in state.query:iter_captures(tree:root(), buf, first, last) do
    local row, col = node:start()
    local kind = state.query.captures[id]
    local key = kind .. ':' .. row .. ':' .. col
    if not state.seen[key] and row >= first and row < last then
      if kind == 'var' and not node:parent():field('type')[1] then
        local _, stop = node:end_()
        queue[#queue + 1] = { key = key, method = 'hover', row = row, col = col, stop = stop }
      elseif kind == 'args' then
        local args = {}
        for arg in node:iter_children() do
          if arg:named() and arg:type() ~= 'comment' then
            if arg:type() == 'keyword_argument' or arg:type():find('splat') then break end
            local r, c = arg:start()
            args[#args + 1] = { row = r, col = c,
              text = arg:type() == 'identifier' and vim.treesitter.get_node_text(arg, buf) or '' }
          end
        end
        if #args > 0 then
          queue[#queue + 1] = { key = key, method = 'signatureHelp', row = args[1].row, col = args[1].col, args = args }
        end
      end
    end
    if #queue >= 48 then break end
  end
  return queue
end

local function cancel(state)
  state.version = state.version + 1
  if state.timer and not state.timer:is_closing() then state.timer:close() end
  if state.request then state.client:cancel_request(state.request) end
  state.timer, state.request = nil, nil
end

local function refresh(state)
  if api.nvim_get_current_buf() ~= state.buf then return end
  cancel(state)
  local buf, client, version = state.buf, state.client, state.version
  local tick = api.nvim_buf_get_changedtick(buf)
  local function active()
    return version == state.version and api.nvim_get_current_buf() == buf
      and tick == api.nvim_buf_get_changedtick(buf) and not client:is_stopped()
  end
  state.timer = vim.defer_fn(function()
    if not active() or fn.mode() == 'i' then return end
    local queue = collect(state)
    local function next_item(i)
      local task = queue[i]
      if not task or not active() then return end
      local line = api.nvim_buf_get_lines(buf, task.row, task.row + 1, false)[1]
      local params = { textDocument = { uri = vim.uri_from_bufnr(buf) }, position = {
        line = task.row, character = vim.str_utfindex(line, client.offset_encoding, task.col, false),
      } }
      local ok, id = client:request('textDocument/' .. task.method, params, function(err, result)
        if not active() then return end
        state.request = nil
        if not err then
          state.seen[task.key] = true
          if result then
            if task.args then arguments(buf, task.args, result)
            else
              local ty = M.type_name(result)
              if ty then label(buf, task.row, task.stop, ': ' .. ty) end
            end
          end
        end
        next_item(i + 1)
      end, buf)
      if ok then state.request = id end
    end
    next_item(1)
  end, 140)
end

local function reset(state)
  cancel(state)
  state.seen = {}
  api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
end

local function disable(state)
  reset(state)
  sessions[state.buf] = nil
  api.nvim_del_augroup_by_id(state.group)
end

function M.toggle(buf, client)
  if sessions[buf] then return disable(sessions[buf]) end
  if client:supports_method('textDocument/inlayHint', buf) then
    local filter = { bufnr = buf }
    local enable = not vim.lsp.inlay_hint.is_enabled(filter)
    vim.lsp.inlay_hint.enable(enable, filter)
    vim.b[buf].reading_inlay = enable
    for _, win in ipairs(fn.win_findbuf(buf)) do api.nvim_win_call(win, highlight) end
    return
  end
  local ok, parser = pcall(vim.treesitter.get_parser, buf, 'python')
  if not ok or not parser then return vim.notify('需要 Python 语法解析器') end
  local group = api.nvim_create_augroup('ReadingHints' .. buf, { clear = true })
  local state = { buf = buf, client = client, parser = parser, group = group, version = 0, seen = {},
    query = vim.treesitter.query.parse('python', [[
      (assignment left: (identifier) @var)
      (call arguments: (argument_list) @args)
    ]]) }
  sessions[buf] = state
  local function on(events, callback)
    api.nvim_create_autocmd(events, { buffer = buf, group = group, callback = callback })
  end
  on({ 'BufEnter', 'WinScrolled', 'InsertLeave' }, function() refresh(state) end)
  on({ 'InsertEnter', 'TextChangedI' }, function() reset(state) end)
  on('TextChanged', function() reset(state); refresh(state) end)
  on('BufLeave', function() cancel(state) end)
  on({ 'BufUnload', 'LspDetach' }, function(ev)
    if ev.event == 'BufUnload' or ev.data.client_id == client.id then disable(state) end
  end)
  refresh(state)
end

return M
