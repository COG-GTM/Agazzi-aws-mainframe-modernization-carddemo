/* Harness-only file control for cicspre.py: EXEC CICS READ looks the key up in the fixed-length
 * records (one per line, key at offset 0) of the file named by $CICS_FILE_<DATASET>; EXEC CICS
 * REWRITE only reports the record. Every call is printed so tests can assert on it. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void dataset(const char *ds, char *name) {
  int n = 0;
  while (n < 8 && ds[n] != ' ' && ds[n] != '\0') n++;
  memcpy(name, ds, n);
  name[n] = '\0';
}

int CICSREAD(char *ds, char *key, char *into, int klen, int rlen) {
  char name[9], env[32], line[4096];
  dataset(ds, name);
  snprintf(env, sizeof env, "CICS_FILE_%s", name);
  printf("READ|%s|%.*s\n", name, klen, key);
  fflush(stdout);
  FILE *f = getenv(env) ? fopen(getenv(env), "r") : NULL;
  if (!f) return 12;
  while (fgets(line, sizeof line, f)) {
    line[strcspn(line, "\n")] = '\0';
    size_t n = strlen(line);
    if (n >= (size_t)klen && memcmp(line, key, klen) == 0) {
      memset(into, ' ', rlen);
      memcpy(into, line, n < (size_t)rlen ? n : (size_t)rlen);
      fclose(f);
      return 0;
    }
  }
  fclose(f);
  return 13;
}

int CICSRWRT(char *ds, char *from, int rlen) {
  char name[9];
  dataset(ds, name);
  printf("REWRITE|%s|%.*s\n", name, rlen, from);
  fflush(stdout);
  return 0;
}
