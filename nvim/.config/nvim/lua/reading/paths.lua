-- Windows 的 LSP、libuv 和缓冲区可能使用不同的盘符大小写与分隔符。
-- 保留磁盘上的拼写，只有比较时才折叠大小写。Unix 文件名中的反斜杠是普通字符。
local M = {}
local windows = vim.fn.has('win32') == 1

function M.normalize(path)
  if not windows or not path then return path end
  return vim.fs.normalize(path, { plain = true, expand_env = false })
end

function M.key(path)
  if not windows or not path then return path end
  return vim.fn.tolower(M.normalize(path))
end

-- 仅用于归属判断和分类，保留首个 /，使顶层 tests/ 与嵌套目录规则一致。
function M.relative(path, root)
  path, root = M.key(path), M.key(root)
  if root and root ~= '/' and vim.startswith(path, root .. '/') then return path:sub(#root + 1) end
end

-- 单文件不应触发对整块磁盘、网络共享、用户目录或公共临时目录的索引。
function M.boundary(path)
  if not path or path == '' or path == '/' or path == vim.fn.expand('~') then return true end
  if not windows then return false end
  path = M.key(path)
  if path:match('^%a:/*$') or path:match('^//[^/]+/[^/]+/*$') then return true end
  for _, var in ipairs({ 'HOME', 'USERPROFILE', 'TMP', 'TEMP', 'TMPDIR' }) do
    if path == M.key(vim.env[var]) then return true end
  end
  return false
end

return M
