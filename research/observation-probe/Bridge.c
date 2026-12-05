#include <pthread.h>
#include <stddef.h>
#include <stdlib.h>
#ifdef OMNIKIT_TEST_COUNTERS
#include <stdatomic.h>
static _Atomic long live_locks = 0;
__attribute__((swiftcall)) long _omnikit_observation_live_locks(void) { return atomic_load(&live_locks); }
#endif

_Static_assert(_Alignof(pthread_mutex_t) <= _Alignof(void *), "mutex needs stricter alignment");
_Static_assert(sizeof(pthread_mutex_t) % sizeof(void *) == 0, "mutex buffer would be undersized");

static pthread_key_t key;
static pthread_once_t once = PTHREAD_ONCE_INIT;
static void checked(int status) { if (status != 0) abort(); }
static void make_key(void) { checked(pthread_key_create(&key, NULL)); }

__attribute__((swiftcall)) size_t _swift_observation_lock_size(void) { return sizeof(pthread_mutex_t); }
__attribute__((swiftcall)) void _swift_observation_lock_init(void *p) {
    checked(pthread_mutex_init((pthread_mutex_t *)p, NULL));
#ifdef OMNIKIT_TEST_COUNTERS
    atomic_fetch_add(&live_locks, 1);
#endif
}
__attribute__((swiftcall)) void _swift_observation_lock_destroy(void *p) {
    checked(pthread_mutex_destroy((pthread_mutex_t *)p));
#ifdef OMNIKIT_TEST_COUNTERS
    atomic_fetch_sub(&live_locks, 1);
#endif
}
__attribute__((swiftcall)) void _swift_observation_lock_lock(void *p) { checked(pthread_mutex_lock((pthread_mutex_t *)p)); }
__attribute__((swiftcall)) void _swift_observation_lock_unlock(void *p) { checked(pthread_mutex_unlock((pthread_mutex_t *)p)); }
__attribute__((swiftcall)) void *_swift_observation_tls_get(void) { checked(pthread_once(&once, make_key)); return pthread_getspecific(key); }
__attribute__((swiftcall)) void _swift_observation_tls_set(void *p) { checked(pthread_once(&once, make_key)); checked(pthread_setspecific(key, p)); }
