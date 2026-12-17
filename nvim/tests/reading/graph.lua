-- 不需要启动语言服务。用实际语法树检查两次调用不串值、分支和重新赋值。
local graph = require('reading.flow.graph')
local flow = require('reading.flow')
local dir = ...
local function find(nodes, name, row, kind)
  for _, v in ipairs(nodes) do
    if v.name == name and v.pos[1] == row and (not kind or v.kind == kind) then return v end
  end
  error(name .. ' @ ' .. row)
end

local function inspect(start, up)
  local got = {}
  flow.show(function(_, _, opts)
    local items = opts.finder()
    for _ = 1, 25 do
      local more = false
      for _, item in ipairs(items) do
        local node = item.node
        got[item.name] = item.file
        if #node.children > 0 and not node.open then node.open, more = true, true end
      end
      if not more then return end
      items = opts.finder()
    end
    error('递归未停止')
  end, start, up, 1)
  return got
end

local cases = {
  py = { 'python', 'from lib import inc as plus', 'def inc(x): return x+1', 'a=plus(42)\nb=plus(99)' },
  lua = { 'lua', 'local mod = require("lib")',
    'local M = {}\nfunction M.inc(x) return x+1 end\nreturn M', 'local a=mod.inc(42)\nlocal b=mod.inc(99)' },
  ts = { 'typescript', "import { inc as plus } from './lib'",
    'export function inc(x:number) { return x+1 }', 'const a=plus(42)\nconst b=plus(99)' },
  c = { 'c', '#include "lib.h"', 'int inc(int x){return x+1;}',
    'int main(void){int a=inc(42);\nint b=inc(99); return b;}' },
}
for ext, data in pairs(cases) do
  local path = vim.fn.getcwd() .. '/tests/reading/flow.' .. ext
  local nodes = graph.build(path, table.concat(vim.fn.readfile(path), '\n'), data[1], dir)
  local row = ext == 'lua' and 15 or 10
  local left, right = find(nodes, 'total', row, '寫入'), find(nodes, 'total', row, '讀取')
  assert(right.up[1].to == find(nodes, 'total', row - 1, '寫入'))
  assert(#left.up == 2 and left.up[1].to == right)
  assert(find(nodes, 'total', row + 1).up[1].to == left)
  local result = inspect(left, true)
  assert(result['3'] and result['20'] and result['120'] and result['5'], ext)
  assert(inspect(left, false).amount, ext)

  local lib = dir .. '/lib.' .. ext
  vim.fn.writefile(vim.split(data[3], '\n'), lib)
  vim.fn.writefile({ 'int inc(int);' }, dir .. '/lib.h')
  local source = data[2] .. '\n' .. data[4]
  local main = dir .. '/main.' .. ext
  nodes = graph.build(main, source, data[1], dir)
  local first, second = inspect(find(nodes, 'a', 2), true), inspect(find(nodes, 'b', 3), true)
  assert(first['1'] == lib and first['42'] and not first['99'], ext .. vim.inspect(first))
  assert(second['1'] == lib and not second['42'] and second['99'], ext)
  local sink = inspect(find(nodes, '42', 2), false)
  assert(sink.a and not sink.b, ext)
end

local source = [[
x = 1
if test:
    x = 2
else:
    x = 3
y = x
x = 4
z = x
]]
local nodes = graph.build('main.py', source, 'python')
local y, z = inspect(find(nodes, 'y', 6), true), inspect(find(nodes, 'z', 8), true)
assert(not y['1'] and y['2'] and y['3'] and not y['4'])
assert(z['4'] and not z['3'] and not z['2'])

nodes = graph.build('main.py', 'def rec(x): return rec(x)\nvalue = rec(1)', 'python')
assert(inspect(find(nodes, 'value', 2), true).rec)

for lang, code in pairs({
  python = 'if a: x=1\nelif b: x=2\nelse: x=3\ny=x',
  lua = 'if a then x=1\nelseif b then x=2\nelse x=3 end\ny=x',
}) do
  nodes = graph.build('sample', code, lang)
  local choices = inspect(find(nodes, 'y', 4), true)
  assert(choices['1'] and choices['2'] and choices['3'])
end

nodes = graph.build('main.py', [[
class C:
    def wrap(self, x=5): return x
    def run(self):
        a = self.wrap(20)
        b = self.wrap()
]], 'python')
local explicit, default = inspect(find(nodes, 'a', 4), true), inspect(find(nodes, 'b', 5), true)
assert(explicit['20'] and not explicit['5'] and default['5'] and not default['20'])
nodes = graph.build('main.ts', [[
class A {
  plus(x: number) { return x + 1 }
  run() { const b = this.plus(9) }
}
]], 'typescript')
local result = inspect(find(nodes, 'b', 3), true)
assert(result['1'] and result['9'])

-- 运行中的 Lua 配置以 lua/ 为模块根目录。
vim.fn.mkdir(dir .. '/lua/mod', 'p')
vim.fn.writefile({ 'local M = {}', 'function M.plus(x) return x+1 end', 'return M' }, dir .. '/lua/mod/init.lua')
nodes = graph.build(dir .. '/lua/mod/main.lua', 'local m = require("mod")\nlocal y=m.plus(9)', 'lua', dir)
assert(inspect(find(nodes, 'y', 2), true)['1'] == dir .. '/lua/mod/init.lua')

-- 同一个文件不能越过指定分析根目录。
nodes = graph.build(dir .. '/lua/main.ts', [[import {inc} from '../lib'
const a=inc(7)]], 'typescript', dir .. '/lua')
assert(find(nodes, 'inc', 2).kind == '未解析調用')

-- 真实项目里遇到的切片、非 self 实例、Lua 多返回值、TS 默认导入和编译条件。
nodes = graph.build('slice.py', [[
class Example:
    def get(this, n): return n
    def run(this):
        k = this.get(3)
        this.values[k::k] = [0]
]], 'python')
assert(inspect(find(nodes, 'k', 5), true)['3'])
nodes = graph.build('multi.lua', 'local a,b = compute()\nlocal t = { key = b }', 'lua')
assert(inspect(find(nodes, 'b', 2), true).compute)
assert(not inspect(find(nodes, 't', 2), true).key)
vim.fn.writefile({ 'export default class A { run(v: number) { return v+1 } }' }, dir .. '/test.ts')
nodes = graph.build(dir .. '/main.ts', [[import Alias from './test'
const a = new Alias()
const result = a.run(3)]], 'typescript', dir)
local values = inspect(find(nodes, 'result', 3), true)
assert(values['1'] and values['3'])
nodes = graph.build('if.c', [[
int f(void) {
  int n = 1;
#if USE_FAST
  n = 2;
#endif
  return n;
}]], 'c')
values = inspect(find(nodes, 'n', 6), true)
assert(values['1'] and values['2'])
print('四语言数据流测试通过')
