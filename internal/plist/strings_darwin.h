#include <stddef.h>
#include <stdbool.h>
// Returns malloc-owned UTF-8 JSON, or NULL for an invalid property list.
char *ebb_plist_strings(const void *bytes, size_t length, const char *keys_json);
char *ebb_plist_dictionary_json(const void *bytes, size_t length);
char *ebb_plist_binary_launch_agent(const void *bytes, size_t length, bool *simple_invocation, size_t *key_count);
