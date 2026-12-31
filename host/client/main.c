/* Calls the library from threads C made, which end while the library is still in use. */
#include "host.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

static void *work(void *bad) {
  for (int i = 0; i < 50; i++)
    if (host_leaves(10) != 1024) *(int *)bad = 1;
  return NULL;
}

int main(void) {
  int bad = 0;

  for (int round = 0; round < 100; round++) {
    pthread_t t[4];

    for (int i = 0; i < 4; i++)
      if (pthread_create(&t[i], NULL, work, &bad)) return 2;
    for (int i = 0; i < 4; i++) pthread_join(t[i], NULL);
  }

  /* 400 threads, four at a time, each with 2047 boxes live. */
  size_t held = host_held();

  printf("%s, %zu bytes held\n", bad ? "wrong count" : "right count", held);
  return bad || held == 0 || held > 4 * 1024 * 1024;
}
