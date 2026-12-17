---Subtract the discount from the order total.
---@param total number
---@param discount number
---@return number
local function apply_discount(total, discount)
  return total - discount
end

---Add a delivery fee after applying the discount.
---@param quantity number
---@return number
local function checkout(quantity)
  local subtotal = quantity * 120
  local total = apply_discount(subtotal, 20)
  total = total + 5
  return total
end

local amount = checkout(3)
assert(amount == 345)
