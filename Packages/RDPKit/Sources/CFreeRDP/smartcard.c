#include "smartcard.h"

#include <pthread.h>
#include <string.h>

#include <freerdp/addin.h>
#include <freerdp/channels/scard.h>
#include <freerdp/client/channels.h>
#include <freerdp/utils/smartcard_operations.h>
#include <winpr/cast.h>
#include <winpr/nt.h>
#include <winpr/stream.h>
#include <winpr/wlog.h>

#define TAG "com.vistara.smartcard"

// FreeRDP's smart card service handles requests, completes them, and frees
// devices with one function each, the same for every session.
static _Atomic(pcIRPRequest) smartcard_irp_request;
static _Atomic(pcFreeDevice) smartcard_free;
static _Atomic(pcIRPResponse) irp_complete;

// FreeRDP's device registration and the stats of the session whose smart
// card service is registering a device. The service registers before it
// returns, on this thread.
static _Thread_local pcRegisterDevice register_device;
static _Thread_local vistara_smart_card_stats *registering_stats;

// The devices of all sessions, each with its session's stats. A session has
// at most one smart card device.
#define VISTARA_SMARTCARD_DEVICES 32
static struct {
    DEVICE *device;
    vistara_smart_card_stats *stats;
} devices[VISTARA_SMARTCARD_DEVICES];
static pthread_mutex_t devices_lock = PTHREAD_MUTEX_INITIALIZER;

static bool remember(DEVICE *device, vistara_smart_card_stats *stats) {
    pthread_mutex_lock(&devices_lock);
    bool remembered = false;
    for (size_t index = 0; index < VISTARA_SMARTCARD_DEVICES && !remembered; index++) {
        if (!devices[index].device) {
            devices[index].device = device;
            devices[index].stats = stats;
            remembered = true;
        }
    }
    pthread_mutex_unlock(&devices_lock);
    return remembered;
}

static vistara_smart_card_stats *stats_of(const DEVICE *device) {
    pthread_mutex_lock(&devices_lock);
    vistara_smart_card_stats *stats = NULL;
    for (size_t index = 0; index < VISTARA_SMARTCARD_DEVICES; index++) {
        if (devices[index].device == device) {
            stats = devices[index].stats;
            break;
        }
    }
    pthread_mutex_unlock(&devices_lock);
    return stats;
}

static void forget(const DEVICE *device) {
    pthread_mutex_lock(&devices_lock);
    for (size_t index = 0; index < VISTARA_SMARTCARD_DEVICES; index++) {
        if (devices[index].device == device) {
            devices[index].device = NULL;
            devices[index].stats = NULL;
        }
    }
    pthread_mutex_unlock(&devices_lock);
}

/// The names in a multi-string: UTF-16 or bytes, each ending in a 0, with
/// one more 0 after the last.
static uint32_t count_names(const BYTE *names, size_t bytes, bool unicode) {
    const size_t unit = unicode ? 2 : 1;
    uint32_t count = 0;
    size_t length = 0;
    for (size_t index = 0; index + unit <= bytes; index += unit) {
        const bool end = unicode ? (names[index] == 0 && names[index + 1] == 0) : names[index] == 0;
        if (!end) {
            length++;
            continue;
        }
        if (length == 0) {
            break;
        }
        count++;
        length = 0;
    }
    return count;
}

/// Counts the readers in a list the remote computer is about to be sent: the
/// response after the I/O completion header, which irp_complete fills in.
static void count_listed_readers(IRP *irp, bool unicode) {
    vistara_smart_card_stats *stats = stats_of(irp->device);
    const size_t end = Stream_GetPosition(irp->output);
    if (!stats || irp->IoStatus != STATUS_SUCCESS || end <= RDPDR_DEVICE_IO_RESPONSE_LENGTH) {
        return;
    }
    wStream view = {0};
    wStream *response = Stream_StaticConstInit(&view, Stream_Buffer(irp->output) + RDPDR_DEVICE_IO_RESPONSE_LENGTH,
                                               end - RDPDR_DEVICE_IO_RESPONSE_LENGTH);
    SMARTCARD_OPERATION operation = {0};
    const UINT32 code = unicode ? SCARD_IOCTL_LISTREADERSW : SCARD_IOCTL_LISTREADERSA;
    if (response && smartcard_irp_device_control_decode_response(response, code, &operation) == SCARD_S_SUCCESS) {
        const ListReaders_Return *list = &operation.ret.listReaders;
        const uint32_t readers = operation.returnCode == SCARD_S_SUCCESS && list->msz
                                     ? count_names(list->msz, list->cBytes, unicode)
                                     : 0;
        atomic_store(&stats->readers_listed, readers);
        atomic_fetch_add(&stats->reader_lists, 1);
    }
    smartcard_operation_free(&operation, FALSE);
}

static UINT complete_list_readers_a(IRP *irp) {
    count_listed_readers(irp, false);
    return atomic_load(&irp_complete)(irp);
}

static UINT complete_list_readers_w(IRP *irp) {
    count_listed_readers(irp, true);
    return atomic_load(&irp_complete)(irp);
}

/// The request's I/O control code, read without moving the stream, which
/// the smart card service reads again: [MS-RDPEFS] 2.2.1.4.5, after the
/// output and input buffer lengths.
static UINT32 io_control_code(IRP *irp) {
    if (irp->MajorFunction != IRP_MJ_DEVICE_CONTROL || Stream_GetRemainingLength(irp->input) < 12) {
        return 0;
    }
    const BYTE *request = Stream_ConstPointer(irp->input);
    return (UINT32)request[8] | (UINT32)request[9] << 8 | (UINT32)request[10] << 16 | (UINT32)request[11] << 24;
}

static UINT counting_irp_request(DEVICE *device, IRP *irp) {
    vistara_smart_card_stats *stats = stats_of(device);
    if (stats) {
        atomic_fetch_add(&stats->requests, 1);
    }
    // Every request is completed by rdpdr's one function, so a list of
    // readers can be counted on its way out.
    pcIRPResponse expected = NULL;
    if (atomic_compare_exchange_strong(&irp_complete, &expected, irp->Complete) || expected == irp->Complete) {
        switch (io_control_code(irp)) {
        case SCARD_IOCTL_LISTREADERSA:
            irp->Complete = complete_list_readers_a;
            break;
        case SCARD_IOCTL_LISTREADERSW:
            irp->Complete = complete_list_readers_w;
            break;
        default:
            break;
        }
    }
    return atomic_load(&smartcard_irp_request)(device, irp);
}

static UINT counting_free(DEVICE *device) {
    vistara_smart_card_stats *stats = stats_of(device);
    if (stats) {
        atomic_store(&stats->device_loaded, false);
    }
    forget(device);
    return atomic_load(&smartcard_free)(device);
}

static UINT register_counting(DEVMAN *devman, DEVICE *device) {
    pcIRPRequest expected_request = NULL;
    pcFreeDevice expected_free = NULL;
    const bool same_request =
        atomic_compare_exchange_strong(&smartcard_irp_request, &expected_request, device->IRPRequest) ||
        expected_request == device->IRPRequest;
    const bool same_free = atomic_compare_exchange_strong(&smartcard_free, &expected_free, device->Free) ||
                           expected_free == device->Free;
    if (!same_request || !same_free || !registering_stats || !remember(device, registering_stats)) {
        WLog_ERR(TAG, "unexpected smart card service; no smart cards are offered");
        return ERROR_INTERNAL_ERROR;
    }
    device->IRPRequest = counting_irp_request;
    device->Free = counting_free;
    const UINT result = register_device(devman, device);
    if (result != CHANNEL_RC_OK) {
        // Not registered, so the service frees the device itself, through
        // the function it set.
        device->Free = atomic_load(&smartcard_free);
        forget(device);
        return result;
    }
    atomic_store(&registering_stats->device_loaded, true);
    return result;
}

UINT VCAPITYPE vistara_smartcard_service_entry(PDEVICE_SERVICE_ENTRY_POINTS entry_points) {
    PDEVICE_SERVICE_ENTRY service = WINPR_FUNC_PTR_CAST(
        freerdp_channels_load_static_addin_entry(VISTARA_SMARTCARD_SERVICE_NAME, NULL, "DeviceServiceEntry", 0),
        PDEVICE_SERVICE_ENTRY);
    if (!service) {
        return ERROR_INTERNAL_ERROR;
    }
    DEVICE_SERVICE_ENTRY_POINTS counted = *entry_points;
    register_device = entry_points->RegisterDevice;
    registering_stats = vistara_smart_card_stats_for(entry_points->rdpcontext);
    counted.RegisterDevice = register_counting;
    const UINT result = service(&counted);
    register_device = NULL;
    registering_stats = NULL;
    return result;
}

bool vistara_smartcard_log_source(const char *file) {
    if (!file) {
        return false;
    }
    // channels/smartcard, libfreerdp/emu/scard, libfreerdp/utils/smartcard_*,
    // and winpr/libwinpr/smartcard: by folder, or by file name where the
    // build reports names alone.
    const char *name = strrchr(file, '/');
    name = name ? name + 1 : file;
    return strstr(file, "/smartcard/") != NULL || strstr(file, "/scard/") != NULL ||
           strncmp(name, "smartcard", strlen("smartcard")) == 0;
}
