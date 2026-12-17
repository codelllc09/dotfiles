def apply_discount(total: int, discount: int) -> int:
    """Subtract the discount from the order total."""
    return total - discount


def checkout(quantity: int) -> int:
    """Add a delivery fee after applying the discount."""
    subtotal = quantity * 120
    total = apply_discount(subtotal, 20)
    total = total + 5
    return total


amount = checkout(3)
assert amount == 345
