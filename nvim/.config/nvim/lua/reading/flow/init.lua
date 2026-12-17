local M = {}
local graph = require('reading.flow.graph')
local ui = require('reading.ui')
local api = vim.api

-- 离开函数时只回到进入它的那个调用点，避免把另一次调用的实参或结果串进来。
local function children(node, up)
  if node.children then return node.children end
  local out = {}
  node.children = out
  if node.cycle or node.depth >= 48 then return out end
  for _, edge in ipairs(up and node.v.up or node.v.down) do
    local stack, accept = node.stack, true
    if up and edge.why == '默認值' and stack then
      accept = not stack.site.supplied[node.v]
    elseif edge.direction == (up and 'leave' or 'enter') then
      stack = { site = edge.call, prev = stack }
    elseif edge.direction and stack then
      accept = stack.site == edge.call
      stack = stack.prev
    end
    if accept then
      local parent = node
      while parent and parent.v ~= edge.to do parent = parent.parent end
      out[#out + 1] = { v = edge.to, parent = node, depth = node.depth + 1,
        why = edge.why, cycle = parent ~= nil, stack = stack }
    end
  end
  return out
end

function M.show(picker, v, up, count)
  local root
  local function reset(value)
    root = { v = value, depth = 0 }
    local budget = 16
    local function expand(node)
      if node.depth >= 6 or budget < 1 then return end
      local nexts = children(node, up)
      if #nexts == 0 or (node ~= root and #nexts > budget) then return end
      node.open, budget = true, budget - #nexts
      for _, child in ipairs(nexts) do expand(child) end
    end
    expand(root)
  end
  reset(v)
  local function title()
    return (up and '值從哪來' or '值到哪去') .. ' · ' .. root.v.name .. '  ·  靜態分析 ' .. count .. ' 個文件'
  end
  local function finder()
    local items = {}
    local function visit(node)
      local value = node.v
      local nexts = children(node, up)
      local why = node.why or '起點'
      if node.depth == 48 then why = '深度上限'
      elseif node == root and #nexts == 0 then why = '範圍內未找到' .. (up and '來源' or '去向') end
      items[#items + 1] = {
        node = node, name = value.name, why = why, pos = value.pos, end_pos = value.end_pos, file = value.file,
        text = table.concat({ value.name, value.kind, why, value.scope or '', value.line, value.file }, ' '),
      }
      if node.open then for _, child in ipairs(nexts) do visit(child) end end
    end
    visit(root)
    return items
  end
  local function move(p, target)
    if p.input:get() ~= '' then p.input:set('') end
    ui.refresh(p, target)
  end
  picker(nil, title(), {
    finder = finder, matcher = { sort = false }, preview = ui.preview,
    format = function(item)
      local n = item.node
      local glyph = n.cycle and '↻ ' or n.open and '▾ ' or #n.children > 0 and '▸ ' or '· '
      local color = ({ ['寫入'] = 'DiagnosticWarn', ['讀取'] = 'DiagnosticInfo',
        ['形參'] = 'Type', ['常量'] = 'Number', ['調用'] = 'Function' })[n.v.kind] or 'Special'
      local place = vim.fs.basename(item.file) .. ':' .. item.pos[1]
      local detail = n.v.scope and ('  ' .. n.v.scope) or ''
      return { { string.rep('  ', math.min(n.depth, 12)) .. glyph, 'DiagnosticHint' },
        { n.v.kind .. '  ', color }, { item.name, 'Identifier' }, { '  ' .. item.why, 'Comment' },
        { '  ' .. place, 'Directory' }, { detail, 'Comment' } }
    end,
    win = ui.keys({ ['<c-l>'] = 'unfold', ['<c-h>'] = 'fold', ['<Tab>'] = 'reverse' }),
    actions = {
      unfold = function(p, item)
        if not item then return end
        local n = item.node
        if #n.children == 0 then return end
        if n.open then return move(p, n.children[1]) end
        n.open = true
        move(p, n)
      end,
      fold = function(p, item)
        if not item then return end
        local n = item.node
        if not n.open then return move(p, n.parent or n) end
        n.open = false
        move(p, n)
      end,
      reverse = function(p, item)
        if not item then return end
        up = not up
        reset(item.node.v)
        p.title = title()
        move(p, root)
      end,
    },
    jump = { tagstack = true }, layout = ui.layout('Ctrl+h/l 收展  ·  Tab 從此處反查  ·  ↵ 進入'),
  })
end

function M.open(picker, up)
  local lang = vim.bo.filetype
  if not vim.tbl_contains({ 'python', 'lua', 'typescript', 'c' }, lang) or vim.bo.buftype ~= '' then
    return vim.notify('數據流暫支持 Python、Lua、TypeScript 和 C 源文件')
  end
  local path = api.nvim_buf_get_name(0)
  if path == '' then return vim.notify('請先給文件命名') end
  if api.nvim_buf_get_offset(0, api.nvim_buf_line_count(0)) > graph.limit then
    return vim.notify('數據流僅分析 200 KiB 以內的文件')
  end
  local root = vim.fs.root(0, '.git') or vim.fs.dirname(path)
  local source = table.concat(api.nvim_buf_get_lines(0, 0, -1, false), '\n')
  local ok, nodes, count = pcall(graph.build, path, source, lang, root)
  if not ok then return vim.notify('無法分析數據流，' .. tostring(nodes), vim.log.levels.WARN) end
  local pos, best = api.nvim_win_get_cursor(0)
  for _, v in ipairs(nodes) do
    if pos[1] == v.pos[1] and pos[2] >= v.pos[2] and pos[2] < v.end_pos[2]
      and (not best or v.end_pos[2] - v.pos[2] < best.end_pos[2] - best.pos[2]) then best = v end
  end
  if not best then return vim.notify('請把光標放在變量、實參、函數名或返回值上') end
  M.show(picker, best, up, count)
end

return M
