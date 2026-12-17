#include <string.h>
#include <stdio.h>
static int inspect(const char *name) {
    int n = strlen(name);
    puts(name);
    return n;
}
int main() { return inspect("ok"); }
static int other(const char *name) { return inspect(name); }
