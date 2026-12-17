local function inspect(name)
  local value = string.upper(name)
  return value .. string.lower(name)
end
local result = inspect("ok")
local upper = function(value) return inspect(value) end
local copy = upper("ok")
