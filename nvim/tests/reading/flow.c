/** Subtract the discount from the order total. */
static int apply_discount(int total, int discount) {
    return total - discount;
}

/** Add a delivery fee after applying the discount. */
static int checkout(int quantity) {
    int subtotal = quantity * 120;
    int total = apply_discount(subtotal, 20);
    total = total + 5;
    return total;
}

int main(void) {
    int amount = checkout(3);
    return amount == 345 ? 0 : 1;
}
