#ifndef EBB_APPLICATION_LOCATIONS_H
#define EBB_APPLICATION_LOCATIONS_H
#include <stdint.h>

typedef struct ebb_locations_cancel ebb_locations_cancel;
typedef struct {
 char *paths;
 uint32_t bytes;
 uint32_t count;
 int status;
} ebb_locations_result;

ebb_locations_cancel *ebb_locations_cancel_new(void);
void ebb_locations_cancel_set(ebb_locations_cancel *state);
void ebb_locations_cancel_free(ebb_locations_cancel *state);
ebb_locations_result ebb_known_application_locations(const char *identifier, ebb_locations_cancel *state);
void ebb_locations_result_free(ebb_locations_result result);
char *ebb_running_application_identifier(int pid,uint64_t started,uint32_t uid);
#endif
