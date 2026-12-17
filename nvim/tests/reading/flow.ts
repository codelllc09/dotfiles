/** Subtract the discount from the order total. */
function applyDiscount(total: number, discount: number): number {
  return total - discount;
}

/** Add a delivery fee after applying the discount. */
function checkout(quantity: number): number {
  const subtotal = quantity * 120;
  let total = applyDiscount(subtotal, 20);
  total = total + 5;
  return total;
}

const amount = checkout(3);
if (amount !== 345) throw new Error("Unexpected total");
