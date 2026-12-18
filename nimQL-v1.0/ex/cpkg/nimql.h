/* CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
 * nimQL - interface of native packages (.so, .dylib, .dll).
 *
 * A package exports:  int nimql_package_init(const nimql_api *api, void *ctx);
 * which declares its predicates with api->register_predicate(ctx, "name", arity, function, "documentation")
 * and returns 1 (0: loading failed). Loading: load_package(name).
 *
 * A predicate function receives the arguments (args[0..arity-1]) and returns 1 (success)
 * or 0 (failure). It builds terms with api->make_* and unifies them with api->unify.
 * api->error(call, "message") raises the exception error(package_error(Package:Name, Message), _).
 * Terms received or built are only valid during the call; so are the texts returned
 * by api->text. Native predicates are deterministic.
 */
#ifndef NIMQL_H
#define NIMQL_H
#include <stdint.h>

#ifdef _WIN32
#  define NIMQL_EXPORT __declspec(dllexport)
#else
#  define NIMQL_EXPORT __attribute__((visibility("default")))
#endif

typedef void *nimql_term;
typedef struct nimql_api nimql_api;
typedef int (*nimql_function)(const nimql_api *api, void *call, nimql_term *args);

enum { NIMQL_VAR = 0, NIMQL_INTEGER = 1, NIMQL_FLOAT = 2, NIMQL_ATOM = 3, NIMQL_STRING = 4, NIMQL_COMPOUND = 5 };

struct nimql_api {
  int version;                                                      /* 1 */
  void (*register_predicate)(void *ctx, const char *name, int arity, nimql_function f, const char *doc);
  int (*kind)(nimql_term t);                                        /* NIMQL_VAR ... NIMQL_COMPOUND */
  int64_t (*integer)(nimql_term t);
  double (*real)(nimql_term t);
  const char *(*text)(void *call, nimql_term t);                    /* atom, string, number, codes */
  const char *(*functor)(nimql_term t, int *arity);
  nimql_term (*argument)(nimql_term t, int i);                      /* i: 1..arity */
  nimql_term (*make_integer)(void *call, int64_t v);
  nimql_term (*make_float)(void *call, double v);
  nimql_term (*make_atom)(void *call, const char *s);
  nimql_term (*make_string)(void *call, const char *s);
  nimql_term (*make_compound)(void *call, const char *f, int n, nimql_term *args);
  nimql_term (*make_list)(void *call, int n, nimql_term *elts);
  nimql_term (*make_var)(void *call);
  int (*unify)(void *call, nimql_term a, nimql_term b);
  void (*error)(void *call, const char *message);
  int (*list_length)(nimql_term t);                                 /* -1: not a list */
  nimql_term (*list_element)(nimql_term t, int i);                  /* i: 0..n-1 */
};

#endif
