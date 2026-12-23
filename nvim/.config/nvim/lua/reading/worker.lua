-- 源码索引工具和项目解释器分开选择。Windows 的管道默认编码可能是 GBK。
local fn = vim.fn
local windows = fn.has('win32') == 1
local python = fn.expand('~/.virtualenvs/main/' .. (windows and 'Scripts/python.exe' or 'bin/python'))
if fn.executable(python) == 0 then
  python = windows and fn.exepath('python.exe') or 'python3'
end

local M = {}

function M.command(...)
  if windows then
    -- 跳过只会打开 Microsoft Store 的应用执行别名。
    if python == '' or python:lower():match('[/\\]windowsapps[/\\]python%.exe$') then return end
    return { python, '-I', '-S', '-X', 'utf8', ... }
  end
  return { python, '-I', '-S', ... }
end

return M
