-- 可选。只读本机的 PlummersSoftwareLLC/Primes 0bb2aca，不执行项目脚本。
local fn = vim.fn
vim.opt.runtimepath:prepend(fn.stdpath('data') .. '/site')
vim.opt.runtimepath:prepend(fn.getcwd() .. '/.config/nvim')
local root = fn.expand('~/Work/Primes')
local function git(...)
  local out = fn.systemlist({ 'git', '-C', root, ... })
  assert(vim.v.shell_error == 0, table.concat(out, '\n'))
  return out
end
assert(git('rev-parse', 'HEAD')[1]:sub(1, 7) == '0bb2aca', '试读点对应 Primes 0bb2aca')
local graph = require('reading.flow.graph')
local langs = { py = 'python', lua = 'lua', ts = 'typescript', c = 'c', h = 'c' }
local times, rows, verified = {}, 0, 0
local checks = {
  ['PrimePython/solution_1/PrimePY.py'] = { 72, 'factor', 5, { 60, 66 } },
  ['PrimeLua/solution_3/prog.lua'] = { 282, 'L1Sieve.Execute', 1, { 255 }, 'l1_sieve.lua' },
  ['PrimeTypeScript/solution_2/src/index.ts'] = { 41, 'factor', 1, { 30, 36 } },
  ['tools/src/commands/benchmark.ts'] = { 144, 'FormatterFactory.getFormatter', 1,
    { 12, 14, 16, 18, 20, 22 }, 'formatter_factory.ts' },
  ['PrimeC/solution_2/sieve_8of30_msubra_extend.c'] = { 496, 'count', 1, { 448, 484, 487, 493 } },
}
for _, path in ipairs(git('ls-files')) do
  local lang = langs[path:match('%.(%w+)$')]
  if lang then
    local file = root .. '/' .. path
    local lines = fn.readfile(file)
    rows = rows + #lines
    local source = table.concat(lines, '\n')
    local start = vim.uv.hrtime()
    local nodes = graph.build(file, source, lang, root)
    times[#times + 1] = (vim.uv.hrtime() - start) / 1e6
    local target = checks[path]
    if target then
      local count = 0
      for _, v in ipairs(nodes) do
        if v.pos[1] == target[1] and v.name == target[2] then
          count = count + 1
          local matches = {}
          for _, edge in ipairs(v.up) do
            if target[5] then assert(vim.fs.basename(edge.to.file) == target[5], path) end
            matches[#matches + 1] = edge.to.pos[1]
          end
          table.sort(matches)
          assert(vim.deep_equal(matches, target[4]), path .. ' ' .. vim.inspect(matches))
        end
      end
      assert(count == target[3], path)
      verified = verified + 1
    end
  end
end
assert(verified == vim.tbl_count(checks))
table.sort(times)
print(('Primes 共 %d 个文件、%d 行，%d 组来源核验通过。单文件建图中位数 %.1f ms，P95 %.1f ms。')
  :format(#times, rows, verified, times[math.ceil(#times / 2)], times[math.ceil(#times * 0.95)]))
