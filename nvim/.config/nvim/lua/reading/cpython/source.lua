-- 同一补丁版本共享一份只读索引；不同调用树、下载回调各自持有版本对象。
local fn = vim.fn
local M = {}
local directory = vim.fs.dirname(debug.getinfo(1, 'S').source:sub(2))
local cache = fn.stdpath('cache') .. '/reading/cpython'
local versions = setmetatable({}, { __mode = 'v' })
local Index = {}
Index.__index = Index

function M.for_version(version)
  if type(version) ~= 'string' then return end
  local suffix = version:match('^3%.%d+%.%d+(.*)$')
  if not suffix or (suffix ~= '' and not suffix:match('^[ab]%d+$') and not suffix:match('^rc%d+$')) then return end
  local index = versions[version]
  if not index then
    index = setmetatable({ version = version, root = cache .. '/v' .. version .. '-index-1/' }, Index)
    versions[version] = index
  end
  return index
end

-- 运行工具的解释器与被查阅的解释器无关，避免老项目缺少 tomllib 等依赖。
local python = fn.expand('~/.virtualenvs/main/bin/python')
if fn.executable(python) == 0 then python = 'python3' end

function M.for_buffer(buf, client, done)
  local config = client.config or {}
  local settings = (client.settings or {}).python or (config.settings or {}).python or {}
  local root = client.root_dir or config.root_dir
  if type(root) ~= 'string' then root = vim.fs.root(buf, { 'pyproject.toml', 'pyrightconfig.json', '.venv', '.git' }) end
  local context = {
    directory = vim.fs.dirname(vim.api.nvim_buf_get_name(buf)), root = root,
    pythonPath = settings.pythonPath, venvPath = settings.venvPath,
  }
  local function finish(result)
    if result.code == 0 then
      local ok, info = pcall(vim.json.decode, result.stdout)
      if ok and type(info) == 'table' then return done(M.for_version(info.version), info.path) end
    end
    done(nil)
  end
  local ok = pcall(vim.system, { python, '-I', '-S', directory .. '/environment.py' }, {
    stdin = vim.json.encode(context), env = config.cmd_env, timeout = 3000,
  }, vim.schedule_wrap(finish))
  if not ok then done(nil) end
end

local function read(self, file)
  local path = self.root .. file .. '.json'
  if fn.filereadable(path) == 0 then return end
  local ok, data = pcall(function() return vim.json.decode(table.concat(fn.readfile(path), '\n')) end)
  if ok and type(data) == 'table' and next(data) then return data end
end

function Index:ready()
  self.exports = self.exports or read(self, 'exports')
  return self.exports ~= nil
end

local function valid(self, file)
  return type(file) == 'string' and file:match('^%w+/.+%.[ch]$') and not file:find('..', 1, true)
    and fn.filereadable(self.root .. file) == 1
end

-- 部分 Argument Clinic 记录只写函数名。用同一源文件的模块定义及方法表
-- 核对归属，不能把任意模块的同名函数当成实现。已有索引无需重新下载。
local function qualified(self, key)
  local module, name = key:match('^([%w_]+)%.([%w_]+)$')
  local entry = name and self.exports[name]
  if not entry or not valid(self, entry.file) or type(entry.impl) ~= 'string' then return end
  local text = table.concat(fn.readfile(self.root .. entry.file), '\n'):gsub('/%*.-%*/', '')
  local macro = entry.impl:gsub('_impl$', ''):upper() .. '_METHODDEF'
  for body in text:gmatch('PyModuleDef_HEAD_INIT%s*,%s*(.-)}%s*;') do
    local token = body:gsub('^%.m_name%s*=%s*', ''):match('^([^,%s]+)')
    local owner = token and token:match('^"([%w_]+)"$')
    if token and token:match('^[%w_]+$') then
      owner = text:match('#%s*define%s+' .. token .. '%s+"([%w_]+)"')
    end
    if owner == module then
      local methods = body:match('%.m_methods%s*=%s*([%w_]+)') or body:match('^[^,]+,[^,]+,[^,]+,%s*([%w_]+)')
      local registrations = methods and text:match('PyMethodDef%s+' .. methods .. '%s*%[%]%s*=%s*{(.-)}%s*;')
      if registrations and registrations:match('%f[%w_]' .. macro .. '%f[^%w_]') then
        self.exports[key] = entry
        return entry
      end
    end
  end
end

function Index:lookup(key, constructor)
  if not self:ready() then return end
  local exports = self.exports
  local entry = constructor and (exports[key .. '.__init__'] or exports[key .. '.__new__']) or exports[key]
  if not entry and not constructor then entry = qualified(self, key) end
  if type(entry) == 'table' and not entry.unavailable and valid(self, entry.file)
    and type(entry.impl) == 'string' and type(entry.row) == 'number' and type(entry.col) == 'number'
    and type(entry.last) == 'number' and entry.row > 0 and entry.last >= entry.row then return entry end
end

-- 同名静态函数优先匹配当前编译单元。其他重名目标不猜，保留调用处。
function Index:definition(name, file, buckets)
  local letter = name:sub(1, 1):lower()
  buckets[letter] = buckets[letter] or read(self, 'symbols-' .. letter) or {}
  local locations = vim.tbl_filter(function(loc) return not loc[5] or loc[1] == file end, buckets[letter][name] or {})
  local same = vim.tbl_filter(function(loc) return loc[1] == file end, locations)
  local loc = #same == 1 and same[1] or #locations == 1 and locations[1]
  if loc and valid(self, loc[1]) then return self.root .. loc[1], { loc[2], loc[3] } end
end

function Index:prepare(done)
  if self:ready() then return done(true) end
  if self.pending then return table.insert(self.pending, done) end
  if fn.isdirectory(self.root) == 1 then
    vim.notify('CPython 索引損壞，請移走目錄後重試：' .. self.root, vim.log.levels.WARN)
    return done(false)
  end
  if fn.executable('curl') == 0 or fn.executable(python) == 0 then
    vim.notify('建立 CPython 索引需要 curl 和 Python 3.11+', vim.log.levels.WARN)
    return done(false)
  end
  self.pending = { done }
  local message = '正在下載 CPython ' .. self.version .. ' 源碼並建立索引…'
  vim.api.nvim_echo({ { message, 'MoreMsg' } }, false, {})
  local function finish(result)
    local callbacks = self.pending
    self.pending = nil
    local ready = result.code == 0 and self:ready()
    if not ready then
      vim.notify('CPython ' .. self.version .. ' 下載、校驗或索引失敗，改看聲明', vim.log.levels.WARN)
    else
      vim.api.nvim_echo({ { 'CPython ' .. self.version .. ' 索引已就緒', 'MoreMsg' } }, false, {})
    end
    for _, cb in ipairs(callbacks) do cb(ready) end
  end
  local ok = pcall(vim.system, { python, '-I', '-S', directory .. '/index.py', cache, self.version }, {}, vim.schedule_wrap(finish))
  if not ok then finish({ code = -1 }) end
end

return M
