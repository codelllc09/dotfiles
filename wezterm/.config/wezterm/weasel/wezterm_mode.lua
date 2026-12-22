-- 小狼毫只向 WezTerm 发布其自身会话的状态，不记录按键及输入内容。
local M = {}
local root = os.getenv('LOCALAPPDATA')
local path = root and (root .. '/wezterm-rime-mode')
local owner, last_mode

local function publish(ctx, token)
  if not path then return end
  local client = ctx:get_property('client_app')
  if client ~= 'wezterm-gui.exe' and client ~= 'wezterm.exe' then return end
  local mode = ctx:get_option('ascii_mode') and 'a'
    or (ctx:get_option('simplification') and '汉' or '漢')
  if owner == token and last_mode == mode then return end
  local f = io.open(path, 'wb')
  if not f then return end
  local written = f:write(mode)
  if f:close() and written then owner, last_mode = token, mode end
end

function M.init(env)
  local ctx = env.engine.context
  -- 小狼毫在创建会话后才填写 client_app。独立标记不持有 Rime 上下文。
  local token = {}
  env.token = token
  env.watch_app = ctx.property_update_notifier:connect(function(c, prop)
    if prop == 'client_app' then publish(c, token) end
  end)
  env.watch_options = ctx.option_update_notifier:connect(function(c, opt)
    if opt == 'ascii_mode' or opt == 'simplification' then publish(c, token) end
  end)
  publish(ctx, token)
end

function M.func(_, env)
  -- 切回已有窗口时，即使选项未变，也要重新发布该会话的状态。
  publish(env.engine.context, env.token)
  return 2 -- kNoop
end

function M.fini(env)
  env.watch_app:disconnect()
  env.watch_options:disconnect()
  if owner == env.token then
    os.remove(path)
    owner, last_mode = nil, nil
  end
end

return M
