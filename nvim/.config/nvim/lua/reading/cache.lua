-- 译文按正文哈希跨文件复用。解释可能含源码，只留在本次会话。
local M = {}
local fn, uv = vim.fn, vim.uv
local root = fn.stdpath('cache') .. '/reading/v1/'
local memory = {}

local function path(key)
  return root .. key:sub(1, 2) .. '/' .. key .. '.json'
end

function M.get(block)
  local key = block.key
  if memory[key] or block.explain then return memory[key] end
  local fd = uv.fs_open(path(key), 'r', 0)
  if not fd then return end
  local data = uv.fs_read(fd, 32768, 0)
  uv.fs_close(fd)
  if not data then return end
  local ok, item = pcall(vim.json.decode, data)
  if ok and type(item) == 'table' and type(item.translation) == 'string'
    and #item.translation <= 24000 and vim.trim(item.translation) ~= '' then
    return item.translation
  end
end

-- 先写入同目录的私有临时文件，多窗口同时写入也不会读到半条译文。
local function save(key, answer)
  local file = path(key)
  if not pcall(fn.mkdir, vim.fs.dirname(file), 'p', 448) then return end -- 0700
  local json = vim.json.encode({ translation = answer })
  local fd, tmp = uv.fs_mkstemp(file .. '.XXXXXX')
  if not fd then return end
  local n = uv.fs_write(fd, json, 0)
  local closed = uv.fs_close(fd)
  if n == #json and closed and uv.fs_rename(tmp, file) then return true end
  uv.fs_unlink(tmp)
end

function M.put(block, answer)
  if not block.explain and save(block.key, answer) then
    memory[block.key] = nil
    return
  end
  if not block.explain then
    vim.notify_once('無法寫入譯文緩存，本次僅保留在內存中', vim.log.levels.WARN)
  end
  if vim.tbl_count(memory) >= 128 then memory = {} end
  memory[block.key] = answer
end

return M
