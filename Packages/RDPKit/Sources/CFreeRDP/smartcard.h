#ifndef VISTARA_SMARTCARD_H
#define VISTARA_SMARTCARD_H

// Smart cards (docs/DESIGN.md, Smart cards): FreeRDP's smart card service,
// which lets the remote computer use the readers of this Mac and the cards in
// them through macOS's PC/SC framework. Vistara wraps it only to count: the
// requests the remote computer makes, and the readers in the last list it was
// given. It never keeps a reader's name, a card's data, or a PIN.
//
// FreeRDP's own log lines from its smart card code can name readers and show
// what a card sent, so their text never leaves the shim
// (vistara_smartcard_log_source).

#include "CFreeRDP.h"

#include <stdatomic.h>
#include <stdbool.h>

// rdpdr.h pulls in WinPR's interlocked lists, deprecated since WinPR 3.27
// but still used by the header itself.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#include <freerdp/channels/rdpdr.h>
#pragma clang diagnostic pop

/// The name rdpdr asks the channel loader for to add a smart card device, as
/// in FreeRDP's devman.c, which does not publish it.
#define VISTARA_SMARTCARD_SERVICE_NAME "smartcard"

/// What one session's smart card device did.
typedef struct {
    atomic_bool device_loaded;
    atomic_uint_fast64_t requests;
    atomic_uint_fast32_t reader_lists;
    atomic_uint_fast32_t readers_listed;
} vistara_smart_card_stats;

/// The stats of the session behind `context`. Implemented in shim.c.
vistara_smart_card_stats *vistara_smart_card_stats_for(rdpContext *context);

/// The smart card service entry point that FreeRDP finds under
/// VISTARA_SMARTCARD_SERVICE_NAME.
UINT VCAPITYPE vistara_smartcard_service_entry(PDEVICE_SERVICE_ENTRY_POINTS entry_points);

/// Whether a log line from `file`, a source file path as WinPR's logger
/// reports it, comes from FreeRDP's smart card code. Such a line's text is
/// replaced with where it came from.
bool vistara_smartcard_log_source(const char *file);

#endif
