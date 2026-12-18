/* pricing - nimQL library (generated on 2026-12-18 17:05).
 * Each function initializes the interpreter on the first call; calls are thread-safe
 * (one call at a time). The returned strings (UTF-8 JSON) are freed with
 * nimql_free. */
#ifndef NIMQL_PRICING_H
#define NIMQL_PRICING_H
#ifdef __cplusplus
extern "C" {
#endif
int nimql_initialize(void);                           /* 1: ready */
char *nimql_query(const char *goal);                  /* {"X": ..} or null (failure); NULL: error */
char *nimql_query_all(const char *goal, int maximum); /* [{"X": ..}, ...]; NULL: error */
int nimql_load(const char *text);                     /* adds clauses; 1: success */
void nimql_free(char *s);
const char *nimql_last_error(void);
void nimql_shutdown(void);
const char *nimql_version(void);
#ifdef __cplusplus
}
#endif
#endif
