-- 在 nvim/ 下用 nvim --clean -l tests/reading/typescript_locations.lua。
-- 需要 typescript-language-server、TypeScript 解析器与 Snacks。
local api, fn = vim.api, vim.fn
-- tempname() 位于 Nvim 自有临时目录，退出时由 Nvim 在 LSP 写完日志后清理。
local dir = fn.tempname() .. ' 閱讀🔭'
fn.mkdir(dir, 'p')
vim.env.XDG_CACHE_HOME, vim.env.XDG_STATE_HOME = dir .. '/cache', dir .. '/state'
vim.opt.runtimepath:prepend(fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(vim.env.SNACKS_RTP or fn.stdpath('data') .. '/site/pack/core/opt/snacks.nvim')
vim.opt.runtimepath:prepend(fn.getcwd() .. '/.config/nvim')
vim.g.mapleader = ' '
-- -l 下改行列数不会同步扩大屏幕网格，分屏重绘可能越界。
assert(#api.nvim__inspect_cell(1, vim.o.lines - 1, vim.o.columns - 1) > 0, '测试网格未覆盖设置的行列')
require('snacks')
require('reading').setup()
-- 仅验证项目内位置，不依赖本机 Node 的源码索引。
require('reading.runtime').detect = function(_, _, _, done) done() end

local function keys(seq)
  api.nvim_feedkeys(vim.keycode(seq), 'mx', false)
  vim.wait(65)
  assert(vim.v.errmsg == '', vim.v.errmsg)
end

-- ts_ls 可能把初始化和自增也报为读。未开启语法高亮时，第一次查阅就要能跳写入。
local function cold_writes()
  local buf = api.nvim_get_current_buf()
  vim.bo[buf].filetype = 'typescript'
  api.nvim_buf_set_lines(buf, 0, -1, false, { 'let k = 0;', 'k++;', 'use(k);', 'obj.k = k;' })
  local h = require('reading.highlights')
  local function read(row, col)
    return { kind = 2, range = {
      start = { line = row, character = col }, ['end'] = { line = row, character = col + 1 },
    } }
  end
  local function kind(row, col) return h.access(buf, read(row, col), 'utf-16') end
  api.nvim_win_set_cursor(0, { 1, 4 })
  h.render(api.nvim_get_current_win(), { read(0, 4), read(1, 0), read(2, 4), read(3, 8) }, 'utf-16')
  h.jump(1, true, 1)
  assert(fn.line('.') == 2, '首次跳转应找到自增写入')
  assert(kind(0, 4) == 3 and kind(2, 4) == 2)
  assert(kind(3, 0) == 2 and kind(3, 4) == 3 and kind(3, 8) == 2, '不能把对象或右值误标成写入')
  api.nvim_buf_set_lines(buf, 1, 2, false, { 'k;' })
  assert(kind(1, 0) == 2, '未保存修改后不能沿用旧树')
  api.nvim_buf_set_lines(buf, 1, 2, false, { 'k += 1;' })
  assert(kind(1, 0) == 3, '未保存时由读变写也要重新判断')
  vim.cmd.bwipeout({ bang = true })
end

cold_writes()

local function ts_locations()
  local path = dir .. '/main.ts'
  fn.writefile({
    'export interface Target { join(x: string): string }',
    'function norm(s: string) { return s.trim() }',
    'export const left: Target = { join(x) { return norm(x) } };',
    'export class Right implements Target { join(x: string) { return x } }',
  }, dir .. '/platform.ts')
  fn.writefile({
    'import { left, Right } from "./platform";',
    'export function combine() { return left.join("a") + new Right().join("b"); }',
  }, path)
  vim.cmd.edit(fn.fnameescape(path))
  vim.bo.filetype = 'typescript'
  local id = assert(vim.lsp.start({
    name = 'ts_ls', root_dir = dir, cmd = { 'typescript-language-server', '--stdio' },
  }))
  local client = assert(vim.lsp.get_client_by_id(id))
  assert(vim.wait(10000, function() return client.initialized end))
  -- 冷启动的 ts_ls 可能先返回空列表，索引完成后同一请求才有两项。
  local requests = 0
  local request, mode = client.request, "empty"
  function client:request(method, params, cb, ...)
    if method == 'textDocument/implementation' then requests = requests + 1 end
    if method == 'textDocument/implementation' and mode then
      local reply = mode
      mode = nil
      return request(self, method, params, function(err, items)
        if reply == 'single' then return cb(err, items[1]) end
        cb(nil, reply == 'empty' and {} or vim.NIL)
      end, ...)
    end
    return request(self, method, params, cb, ...)
  end
  local function check(key)
    local p
    api.nvim_win_set_cursor(0, { 2, 40 })
    keys(key)
    assert(vim.wait(10000, function()
      p = Snacks.picker.get()[1]
      return p and not p:is_active() and p:current()
    end), key .. ' 缺少声明或候选')
    local rows, left, roots = {}, nil, 0
    for i, item in ipairs(p:items()) do
      if item.origin and item.name == 'left.join' then left = i end
      if item.origin then
        roots = roots + 1
        assert(item.file == dir .. '/platform.ts')
        assert(item.pos[2] == ({ [1] = 26, [3] = 30, [4] = 39 })[item.pos[1]])
        rows[item.pos[1]] = { item.name, require('reading.outgoing').format(item)[1][1]:sub(1, 6) }
      end
    end
    assert(roots == 3 and vim.deep_equal(rows, {
      [1] = { 'Target.join', '聲明' }, [3] = { 'left.join', '候選' }, [4] = { 'Right.join', '候選' },
    }), vim.inspect(rows))
    if key == ' ro' then
      p.list:view(assert(left), 1, true)
      p:action('expand_call')
      assert(vim.wait(5000, function()
        return vim.iter(p:items()):any(function(i) return i.name == 'norm' and i.pos[1] == 2 end)
      end))
    else
      assert(vim.wait(5000, function()
        return vim.iter(p:items()):any(function(i) return i.name == 'combine' and i.pos[1] == 2 end)
      end), '接口的原始调用者也应保留')
    end
    p:close()
    vim.wait(100)
  end
  local ok, err = pcall(function()
    check(' ro')
    mode = 'null'
    check(' ri')
    assert(requests == 4, requests)
    mode = 'single'
    keys(' ro')
    assert(vim.wait(5000, function()
      local p = Snacks.picker.get()[1]
      return p and not p:is_active() and #p:items() == 2 and p:items()[2].node.ts_candidate
    end), '单个 Location 也要保留')
    assert(requests == 5, requests)
    Snacks.picker.get()[1]:close()
  end)
  client:stop()
  local stopped = vim.wait(3000, function() return not vim.lsp.get_client_by_id(id) end)
  assert(ok, err)
  assert(stopped, '等待 TypeScript 语言服务退出')
end

local ok, err = xpcall(ts_locations, debug.traceback)
assert(ok, err)
print('TypeScript 签名与实现候选测试通过')
