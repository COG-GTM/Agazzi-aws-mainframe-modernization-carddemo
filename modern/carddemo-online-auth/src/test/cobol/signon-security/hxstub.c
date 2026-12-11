/* Harness-only CICS stand-ins for GnuCOBOL (see cicspre.py).
 * HXFILE: KSDS emulation over HX_DATA/<DATASET>.dat, one fixed-length record per line, key at
 *         offset 0. RESP values follow CICS: 0 NORMAL, 13 NOTFND, 14 DUPREC.
 * HXCOMM: COMMAREA read from HX_COMMAREA_IN / written to HX_COMMAREA_OUT.
 * CEE3ABD: LE abend -> exit code 16. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAXREC 256
#define MAXRECS 512

static char recs[MAXRECS][MAXREC + 1];
static int nrecs;
static char held_ds[9], held_key[MAXREC + 1];

static void ds_path(const char *ds, char *path, size_t n) {
  char name[9];
  memcpy(name, ds, 8);
  name[8] = 0;
  for (int i = 7; i >= 0 && name[i] == ' '; i--) name[i] = 0;
  snprintf(path, n, "%s/%s.dat", getenv("HX_DATA") ? getenv("HX_DATA") : ".", name);
}

static void load(const char *path) {
  char line[MAXREC + 8];
  FILE *f = fopen(path, "r");
  nrecs = 0;
  if (!f) return;
  while (nrecs < MAXRECS && fgets(line, sizeof line, f)) {
    line[strcspn(line, "\n")] = 0;
    strncpy(recs[nrecs++], line, MAXREC);
  }
  fclose(f);
}

static int cmp(const void *a, const void *b) { return strncmp(a, b, 8); }

static void save(const char *path) {
  FILE *f = fopen(path, "w");
  qsort(recs, nrecs, sizeof recs[0], cmp);
  for (int i = 0; i < nrecs; i++) fprintf(f, "%s\n", recs[i]);
  fclose(f);
}

static int find(const char *key, int klen) {
  for (int i = 0; i < nrecs; i++)
    if (strncmp(recs[i], key, klen) == 0) return i;
  return -1;
}

int HXFILE(char *op, char *ds, char *area, int *len, char *key, int *klen, int *resp) {
  char path[512];
  int idx;
  ds_path(ds, path, sizeof path);
  load(path);
  if (strncmp(op, "READ ", 5) == 0) {
    idx = find(key, *klen);
    if (idx < 0) { *resp = 13; return 0; }
    memset(area, ' ', *len);
    memcpy(area, recs[idx], strlen(recs[idx]) < (size_t)*len ? strlen(recs[idx]) : (size_t)*len);
    memcpy(held_ds, ds, 8);
    memcpy(held_key, key, *klen);
    held_key[*klen] = 0;
    *resp = 0;
  } else if (strncmp(op, "WRITE ", 6) == 0) {
    if (find(key, *klen) >= 0) { *resp = 14; return 0; }
    memcpy(recs[nrecs], area, *len);
    recs[nrecs++][*len] = 0;
    save(path);
    *resp = 0;
  } else if (strncmp(op, "REWRITE", 7) == 0) {
    idx = memcmp(held_ds, ds, 8) == 0 ? find(held_key, strlen(held_key)) : -1;
    if (idx < 0) { *resp = 16; return 0; }
    memcpy(recs[idx], area, *len);
    recs[idx][*len] = 0;
    save(path);
    *resp = 0;
  } else if (strncmp(op, "DELETE", 6) == 0) {
    idx = *klen > 0 ? find(key, *klen)
                    : (memcmp(held_ds, ds, 8) == 0 ? find(held_key, strlen(held_key)) : -1);
    if (idx < 0) { *resp = 13; return 0; }
    memmove(recs[idx], recs[idx + 1], (size_t)(nrecs - idx - 1) * sizeof recs[0]);
    nrecs--;
    save(path);
    *resp = 0;
  } else {
    *resp = 0;
  }
  return 0;
}

int HXCOMM(char *op, char *area, int *len) {
  const char *path = getenv(*op == 'R' ? "HX_COMMAREA_IN" : "HX_COMMAREA_OUT");
  FILE *f;
  if (!path) return 0;
  if (*op == 'R') {
    memset(area, ' ', *len);
    if ((f = fopen(path, "rb"))) { fread(area, 1, *len, f); fclose(f); }
  } else if ((f = fopen(path, "wb"))) {
    fwrite(area, 1, *len, f);
    fclose(f);
  }
  return 0;
}

int CEE3ABD(int *code, int *timing) {
  (void)timing;
  fflush(stdout);
  fprintf(stderr, "CEE3ABD %d\n", *code);
  exit(16);
}
