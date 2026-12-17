-- 固定一版参考源码。目录为空时先询问，仅下载清单中的公开文件，不传项目内容。
local fn, uv = vim.fn, vim.uv
local M = { version = '3.15.2' }
M.root = fn.stdpath('cache') .. '/reading/cpython/v' .. M.version .. '/'
local hashes = {
  ['Objects/listobject.c'] = 'b82c7d7e4741ebd2fdb83b68d99ecbbda9f4df59e7f00be13b2812901d1d4753',
  ['Python/bltinmodule.c'] = 'ea1d99faf2b7dbf67365624e31662bea10eebdc4be9ad8e033a88e96df538408',
  ['Objects/abstract.c'] = '000c079b34d6d9a6074cead81c04ab3e46e3682942acdce6786096bc43fc6b41',
  ['Objects/longobject.c'] = '5b5b37acd04a898fd70ac747da13cf208e8727f984d88ad340bc6fa126abd530',
  ['Include/internal/pycore_list.h'] = 'f983d9e693f55b17ac14e1cedcb9b09f0e31502071c0295b61984d883841ff47',
  ['Include/refcount.h'] = 'c22db293ec4f6ed026fd9cc2c43d58381530ef1a9d2834f248ea33f28c76ad07',
  ['Python/errors.c'] = '16985f15e0834108a4c6dfbdf0f1fd1986a76a4fe447e5d642f0a4fc0b99eb5e',
}

local function save(file, data)
  local path = M.root .. file
  if fn.sha256(data) ~= hashes[file] then return false end
  if not pcall(fn.mkdir, vim.fs.dirname(path), 'p', 448) then return false end
  local fd, tmp = uv.fs_mkstemp(path .. '.XXXXXX')
  if not fd then return false end
  local n = uv.fs_write(fd, data, 0)
  local closed = uv.fs_close(fd)
  if closed and n == #data and uv.fs_chmod(tmp, 292) and uv.fs_rename(tmp, path) then return true end
  uv.fs_unlink(tmp)
  return false
end

local downloading = false
function M.prepare(done)
  local missing = {}
  for file, digest in pairs(hashes) do
    local path = M.root .. file
    if fn.filereadable(path) == 0 or fn.sha256(table.concat(fn.readfile(path, 'b'), '\n')) ~= digest then
      missing[#missing + 1] = file
    end
  end
  if #missing == 0 then return done(true) end
  if downloading then
    vim.notify('正在缓存 CPython 源码，请稍后再查')
    return done(false)
  end
  local msg = ('下载 CPython %s 参考源码到本机？\n来自 GitHub 的 python/cpython，约 620 KB，仅下载和校验源码。'):format(M.version)
  if fn.executable('curl') == 0 or fn.confirm(msg, '&Yes 下载\n&No 只看声明', 2) ~= 1 then
    return done(false)
  end
  downloading = true
  vim.notify('正在缓存 CPython ' .. M.version .. ' 参考源码…')
  local function next_file()
    local file = table.remove(missing)
    if not file then
      downloading = false
      return done(true)
    end
    local url = 'https://raw.githubusercontent.com/python/cpython/v' .. M.version .. '/' .. file
    vim.system({ 'curl', '--disable', '--proto', '=https', '--max-filesize', '512000',
      '-fsS', '--connect-timeout', '6', '--max-time', '20', url }, {}, vim.schedule_wrap(function(result)
      if result.code == 0 and save(file, result.stdout) then return next_file() end
      downloading = false
      vim.notify('下载或校验失败，改看类型声明：' .. file, vim.log.levels.WARN)
      done(false)
    end))
  end
  next_file()
end

return M
