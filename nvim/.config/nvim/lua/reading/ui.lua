local M = {}

function M.keys(bindings)
  local keys = {}
  for key, action in pairs(bindings) do
    keys[key] = { action, mode = { 'i', 'n' } }
  end
  return { input = { keys = keys } }
end

-- 动态列表刷新后优先留在原项目。按过滤后的序号定位，不使用未过滤列表的行号。
function M.refresh(picker, target)
  if picker.closed then return end
  picker:find({ refresh = true, on_done = function()
    if picker.closed or not target then return end
    for item, i in picker:iter() do
      if item == target or item.node == target or (item.header and item.bucket == target) then
        picker.list:view(i, math.max(1, i - math.floor(picker.list:height() / 2)), true)
        return
      end
    end
  end })
end

function M.layout(hint)
  return { layout = {
    box = 'vertical', border = 'rounded', title = ' {title} ', width = 0.92, height = 0.92, max_width = 120,
    { win = 'input', height = 1, border = 'bottom' },
    { win = 'list', height = 0.42, min_height = 4 },
    { win = 'preview', border = 'top', title = ' ' .. hint .. ' ' },
  } }
end

function M.inside(path, root)
  return root and root ~= '/' and vim.startswith(path, root .. '/')
end

-- 持久化坐标可能来自已截短的文件。只为 Snacks 实际显示或选择的条目检查行数。
function M.saved_resolver()
  local counts = {}
  return function(item)
    local row, path = item.pos[1], item.file
    if row <= 1 then return end
    local last = counts[path]
    if not last then
      local stat = vim.uv.fs_stat(path)
      if not stat or stat.type ~= 'file' then return end
      local file = io.open(path, 'rb')
      if not file then return end
      local lines, tail = 0, 0
      while lines < row do
        local chunk = file:read(65536)
        if not chunk then break end
        local at = 0
        while lines < row do
          at = chunk:find('\n', at + 1, true)
          if not at then break end
          lines = lines + 1
        end
        tail = chunk:sub(-1) == '\n' and 0 or 1
      end
      file:close()
      if lines >= row then return end
      last = math.max(1, lines + tail)
      counts[path] = last
    end
    if row > last then item.pos = { last, 0 } end
  end
end

-- 只影响预览窗口，同一行有多处调用时能分辨具体位置。
function M.clear_match(win)
  local id = vim.w[win].reading_match
  if id then
    vim.fn.matchdelete(id, win)
    vim.w[win].reading_match = nil
  end
end

function M.preview(ctx)
  M.clear_match(ctx.win)
  -- LSP 坐标以未保存的内容为准。仅复用完全匹配的已加载文件，不创建缓冲区。
  if not ctx.item.buf and ctx.item.file then
    local path = require('snacks.picker.util').path(ctx.item)
    local buf = vim.fn.bufnr(path)
    if buf > 0 and vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == ''
      and vim.api.nvim_buf_get_name(buf) == path then ctx.item.buf = buf end
  end
  require('snacks.picker.preview').file(ctx)
  local first, last = ctx.item.pos, ctx.item.end_pos
  if last and first and first[1] == last[1] and last[2] > first[2] then
    vim.w[ctx.win].reading_match = vim.fn.matchaddpos('IncSearch',
      { { first[1], first[2] + 1, last[2] - first[2] } }, 110, -1, { window = ctx.win })
  end
end

return M
