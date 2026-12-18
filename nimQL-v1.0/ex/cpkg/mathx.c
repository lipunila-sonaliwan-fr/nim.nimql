/* CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
 * Example of a nimQL native package: gcd/3, list_sum/2, greet/2.
 *   zig cc -shared -O2 -I. -o mathx.so mathx.c      (Linux)
 *   zig cc -shared -O2 -I. -o mathx.dylib mathx.c   (macOS)
 *   zig cc -shared -O2 -I. -target x86_64-windows -o mathx.dll mathx.c
 *   ?- load_package(mathx), gcd(12, 18, X).
 */
#include <stdio.h>
#include "nimql.h"

static int gcd(const nimql_api *api, void *call, nimql_term *a) {
  if (api->kind(a[0]) != NIMQL_INTEGER || api->kind(a[1]) != NIMQL_INTEGER) {
    api->error(call, "gcd: two integers expected");
    return 0;
  }
  int64_t x = api->integer(a[0]), y = api->integer(a[1]);
  if (x < 0) x = -x;
  if (y < 0) y = -y;
  while (y) { int64_t t = x % y; x = y; y = t; }
  return api->unify(call, a[2], api->make_integer(call, x));
}

static int list_sum(const nimql_api *api, void *call, nimql_term *a) {
  int n = api->list_length(a[0]);
  if (n < 0) { api->error(call, "list expected"); return 0; }
  double s = 0; int real = 0; int64_t si = 0;
  for (int i = 0; i < n; i++) {
    nimql_term e = api->list_element(a[0], i);
    if (api->kind(e) == NIMQL_FLOAT) { real = 1; s += api->real(e); }
    else { si += api->integer(e); s += (double)api->integer(e); }
  }
  return api->unify(call, a[1], real ? api->make_float(call, s) : api->make_integer(call, si));
}

static int greet(const nimql_api *api, void *call, nimql_term *a) {
  char buffer[256];
  snprintf(buffer, sizeof buffer, "Hello %s!", api->text(call, a[0]));
  nimql_term args[2] = { api->make_atom(call, "en"), api->make_string(call, buffer) };
  return api->unify(call, a[1], api->make_compound(call, "greeting", 2, args));
}

NIMQL_EXPORT int nimql_package_init(const nimql_api *api, void *ctx) {
  if (api->version < 1) return 0;
  api->register_predicate(ctx, "gcd", 3, gcd, "gcd(+A, +B, -D): greatest common divisor.");
  api->register_predicate(ctx, "list_sum", 2, list_sum, "list_sum(+Numbers, -Sum): sum of a list of numbers.");
  api->register_predicate(ctx, "greet", 2, greet, "greet(+Name, -Term): greeting(en, \"Hello Name!\").");
  return 1;
}
