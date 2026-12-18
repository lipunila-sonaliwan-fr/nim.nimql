#include <stdio.h>
#include "pricing.h"

int main(void) {
    if (!nimql_initialize()) { fprintf(stderr, "init: %s\n", nimql_last_error()); return 1; }
    char *r = nimql_query("price(book, 8, P)");
    printf("child price: %s\n", r);
    nimql_free(r);
    r = nimql_query_all("member(A, [10, 30, 70]), category(A, C)", 0);
    printf("categories: %s\n", r);
    nimql_free(r);
    r = nimql_query("price(dvd, 30, P)");
    printf("unknown product: %s\n", r ? r : "(error)");
    nimql_free(r);
    nimql_shutdown();
    return 0;
}
