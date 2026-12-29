#ifndef CFREERDP_H
#define CFREERDP_H

// Narrow C interface between RDPKit and FreeRDP.
//
// This header deliberately includes no FreeRDP or WinPR headers: Swift sees
// only the functions and opaque types declared here. Every FreeRDP call in
// the implementation is checked against the headers of the pinned version.
//
// A session is not thread-safe. Call all functions for one session from the
// same thread, except vistara_session_abort() and vistara_session_wake().

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#if __has_feature(nullability)
#pragma clang assume_nonnull begin
#endif

/// Receives one line of FreeRDP's log: its level (0 trace to 5 fatal), the
/// function that logged it, and the text. Called on any thread.
typedef void (*vistara_log_sink)(uint32_t level, const char *function, const char *text);

/// Sends all of FreeRDP's and WinPR's log messages to `sink` instead of the
/// console, and sets the level below which messages are dropped (0 trace to
/// 6 off). Binary data, images, and packets are never passed on. Call once,
/// before the first session.
void vistara_logging_install(vistara_log_sink sink, uint32_t level);

/// Changes the level set by vistara_logging_install().
void vistara_logging_set_level(uint32_t level);

/// Version of the FreeRDP library this process is linked against, for example
/// "3.33.1". The string has static storage and must not be freed.
const char *vistara_freerdp_version(void);

/// One FreeRDP instance together with its context.
typedef struct vistara_session vistara_session;

/// Allocates a FreeRDP instance and its context. Returns NULL on failure.
/// The caller owns the result and releases it with vistara_session_destroy().
vistara_session *_Nullable vistara_session_create(void);

/// Disconnects if needed, then frees the context and the instance. Passing
/// NULL is allowed.
void vistara_session_destroy(vistara_session *_Nullable session);

/// The certificate a server presented. FreeRDP verifies nothing itself and
/// keeps no certificate store of its own: every certificate comes here.
/// One of the remote computer's monitors, in remote pixels relative to the
/// primary monitor's top left, which is at the origin.
typedef struct {
    int32_t x;
    int32_t y;
    uint32_t width;
    uint32_t height;
    bool is_primary;
    /// Desktop scale in percent, 100 to 500.
    uint32_t scale_percent;
} vistara_monitor;

/// RDP's limit on monitors in one session.
#define VISTARA_MAX_MONITORS 16

typedef struct {
    const char *host;
    uint16_t port;
    /// The server's certificate followed by the rest of the chain it sent,
    /// as PEM text of `pem_length` bytes. Valid during the callback only.
    const char *pem;
    size_t pem_length;
    /// The gateway's certificate; host and port are then the gateway's.
    bool is_gateway;
} vistara_certificate;

/// Decides whether to continue with a certificate. Called on the thread that
/// runs vistara_session_connect(), which blocks until this returns.
typedef bool (*vistara_certificate_decider)(void *_Nullable context,
                                            const vistara_certificate *certificate);

/// What a gateway shows before connecting: a notice, or terms to accept.
/// `text` is UTF-16 of `length` code units, valid during the call only.
/// Returns true to accept and connect. Called on the thread that runs
/// vistara_session_connect().
typedef bool (*vistara_gateway_message_decider)(void *_Nullable context, bool is_consent, bool must_be_shown,
                                                bool requires_consent, const uint16_t *text, size_t length);

/// A Mac folder shared with the remote computer as a drive.
typedef struct {
    /// The drive's name on the remote computer.
    const char *name;
    /// The folder's absolute path.
    const char *path;
    /// Refuse every request that would change something in the folder.
    bool read_only;
} vistara_shared_folder;

typedef struct {
    const char *host;
    uint16_t port;
    const char *username;
    const char *_Nullable domain;
    const char *password;
    uint32_t width;
    uint32_t height;
    /// Desktop scale in percent, 100 to 500.
    uint32_t scale_percent;
    /// When false, the server may negotiate TLS without Network Level
    /// Authentication. Legacy RDP security is never offered.
    bool require_nla;
    /// Ask the server to play sound on the remote computer instead of sending it.
    bool play_audio_on_remote;
    /// Load the sound channel and play the remote computer's sound through
    /// this Mac's default output. Ignored with play_audio_on_remote. With
    /// neither, the server is told not to play sound at all.
    bool play_audio_here;
    /// Load the clipboard channel and share text both ways. When false the
    /// channel is not loaded, so no clipboard data can pass in either direction.
    bool share_clipboard;
    /// Also copy files both ways. Needs share_clipboard; without it, the
    /// clipboard channel lets only text pass.
    bool copy_files;
    /// The folders to share, each as one drive. With none, the device
    /// redirection channel is not loaded, so nothing on this Mac is shared.
    /// Nothing else is ever shared: not the home folder, not other drives,
    /// and not drives plugged in later.
    const vistara_shared_folder *_Nullable shared_folders;
    size_t shared_folder_count;
    /// Several monitors, laid out as the remote computer should see them; the
    /// desktop is then their bounding box and width, height, and
    /// scale_percent are ignored. With fewer than two, one monitor of
    /// width x height. At most VISTARA_MAX_MONITORS are used.
    const vistara_monitor *_Nullable monitors;
    size_t monitor_count;
    /// The keyboard to announce: a Windows keyboard layout identifier, or 0
    /// to leave the layout to the server. A type of 0 keeps FreeRDP's IBM
    /// enhanced keyboard; otherwise type, subtype, and function keys are sent.
    uint32_t keyboard_layout;
    uint32_t keyboard_type;
    uint32_t keyboard_subtype;
    uint32_t keyboard_function_keys;
    /// Asked about every server certificate, the gateway's too. With NULL,
    /// every certificate is rejected: nothing is ever accepted silently.
    vistara_certificate_decider _Nullable decide_certificate;
    void *_Nullable decide_certificate_context;
    /// The RD Gateway to go through, or NULL to connect directly. Only its
    /// HTTP transport is used, over WebSocket where offered.
    const char *_Nullable gateway_host;
    uint16_t gateway_port;
    /// Sign in to the gateway with username, domain, and password above.
    bool gateway_same_credentials;
    /// The gateway's own account, when not gateway_same_credentials.
    const char *_Nullable gateway_username;
    const char *_Nullable gateway_domain;
    const char *_Nullable gateway_password;
    /// Asked about a message the gateway shows. With NULL, a notice is
    /// accepted and consent declined.
    vistara_gateway_message_decider _Nullable decide_gateway_message;
    void *_Nullable decide_gateway_message_context;
    /// Offer the remote computer the printer "Vistara" and keep what it
    /// prints in this folder, which must exist; NULL offers no printer. With
    /// neither a printer nor shared folders, the device redirection channel
    /// is not loaded.
    const char *_Nullable print_folder;
    /// The program to start in place of the desktop (RemoteApp), as the
    /// remote computer publishes it: "||ALIAS" or a path. NULL shows the
    /// desktop. Its windows are reported by vistara_session_take_remote_windows().
    const char *_Nullable remote_app_program;
    /// Passed to the program; NULL or empty for none.
    const char *_Nullable remote_app_arguments;
    /// Let the remote computer use this Mac's smart cards: every reader and
    /// the card in it, as they come and go. When false, no smart card device
    /// is offered. With neither smart cards, a printer, nor shared folders,
    /// the device redirection channel is not loaded.
    bool use_smart_cards;
    /// For tests only: with both set and use_smart_cards, the remote computer
    /// sees FreeRDP's emulated card, made from this certificate and private
    /// key (PEM) with the password as its PIN, in place of this Mac's readers.
    const char *_Nullable emulated_card_certificate;
    const char *_Nullable emulated_card_key;
} vistara_connect_options;

typedef enum {
    VISTARA_CONNECT_OK = 0,
    /// The server's certificate was rejected by the decider, or there was none.
    VISTARA_CONNECT_CERTIFICATE_UNTRUSTED = 1,
    VISTARA_CONNECT_AUTHENTICATION_FAILED = 2,
    /// vistara_session_abort() was called.
    VISTARA_CONNECT_CANCELLED = 3,
    /// Anything else; see vistara_session_last_error_code().
    VISTARA_CONNECT_FAILED = 4,
} vistara_connect_result;

/// Connects with Network Level Authentication and blocks until the
/// connection is established or has failed. A session connects at most once.
vistara_connect_result vistara_session_connect(vistara_session *session,
                                               const vistara_connect_options *options);

/// Makes a running vistara_session_connect() fail and a later
/// vistara_session_poll() return false, as soon as FreeRDP notices. This is
/// the one function that may be called from another thread while the session
/// is in use: it only signals an event. The caller must make sure the session
/// is not destroyed concurrently.
void vistara_session_abort(vistara_session *session);

/// Text the remote computer copied since the last call, as UTF-8 with the
/// remote's line endings, or NULL. The caller frees it with free().
char *_Nullable vistara_session_take_remote_text(vistara_session *session);

/// Offers text (UTF-8) to the remote computer as this Mac's clipboard. The
/// remote computer asks for it when someone pastes there. Does nothing
/// without the clipboard channel.
void vistara_session_offer_local_text(vistara_session *session, const char *text);

/// Whether the clipboard channel came up, and how many bytes of clipboard
/// data were sent to the remote computer. For tests.
bool vistara_session_clipboard_connected(vistara_session *session);
uint64_t vistara_session_clipboard_bytes_sent(vistara_session *session);

// MARK: Files through the clipboard

/// A file or folder on this Mac to offer to the remote computer.
typedef struct {
    /// Its path below what was copied, as the remote computer sees it: parts
    /// separated by "\", UTF-8, at most 259 UTF-16 code units.
    const char *name;
    /// Its absolute path on this Mac. Ignored for folders.
    const char *path;
    uint64_t size;
    bool is_folder;
    /// The file's device and inode when it was listed. A file read later must
    /// still be that file: one put in its place is not read.
    uint64_t device;
    uint64_t inode;
} vistara_local_file;

/// Offers files and folders to the remote computer as this Mac's clipboard,
/// in place of any text, in the order given: a folder before what is in it.
/// Nothing is read until the remote computer asks for a file's contents, and
/// then only from a regular file at `path` that is still the one listed;
/// symbolic links are not followed. An empty list offers nothing. Returns
/// false, offering nothing, when the connection does not copy files. While
/// the remote computer holds a lock on an earlier offer, it keeps reading
/// that offer's files.
bool vistara_session_offer_local_files(vistara_session *session, const vistara_local_file *_Nullable files,
                                       size_t count);

/// One entry of the remote computer's file list.
typedef struct {
    /// Its path below what was copied, parts separated by "\", UTF-8 as the
    /// remote computer sent it: not checked, so never use it as a path as is.
    /// Empty if it was not valid UTF-16.
    char *name;
    uint64_t size;
    /// Whether the remote computer said how large it is.
    bool has_size;
    bool is_folder;
} vistara_remote_file;

/// The files the remote computer copied, if they changed since the last call:
/// an empty list once it copies something else. `list_id` names the list for
/// vistara_session_start_fetch(). Free the list with vistara_remote_files_free().
bool vistara_session_take_remote_files(vistara_session *session, vistara_remote_file *_Nullable *_Nonnull files,
                                       size_t *count, uint64_t *list_id);
void vistara_remote_files_free(vistara_remote_file *_Nullable files, size_t count);

/// One file to fetch from the remote computer's list.
typedef struct {
    /// Its index in the remote computer's list.
    uint32_t list_index;
    /// Where to write it: a file that does not exist yet, in a folder that does.
    const char *destination;
} vistara_fetch_item;

typedef enum {
    VISTARA_FETCH_IDLE = 0,
    VISTARA_FETCH_RUNNING = 1,
    VISTARA_FETCH_DONE = 2,
    VISTARA_FETCH_CANCELLED = 3,
    /// The remote computer refused a file, or sent less than it listed.
    VISTARA_FETCH_REFUSED = 4,
    /// A file could not be written here; see os_error.
    VISTARA_FETCH_WRITE_FAILED = 5,
    /// The remote computer copied something else first, and could not lock
    /// its files for the fetch.
    VISTARA_FETCH_LIST_CHANGED = 6,
    /// The clipboard channel closed.
    VISTARA_FETCH_CHANNEL_CLOSED = 7,
} vistara_fetch_state;

typedef struct {
    vistara_fetch_state state;
    uint64_t bytes_received;
    /// The size of every file to fetch whose size is known so far.
    uint64_t bytes_expected;
    uint32_t files_done;
    uint32_t file_count;
    int32_t os_error;
} vistara_fetch_status;

/// Starts fetching files of the list `list_id` in the background, one after
/// the other and in parts, writing each to its destination. Folders are not
/// fetched: the caller creates them. Returns false, starting nothing, when a
/// fetch is running, the list is no longer the current one, or an item is not
/// a file in it. A file that fails is removed; files already fetched stay.
/// Where the remote computer supports it, the fetch locks its files until it
/// ends, so the remote computer copying something else does not end it.
bool vistara_session_start_fetch(vistara_session *session, uint64_t list_id, const vistara_fetch_item *items,
                                 size_t count);

/// Ends a running fetch and removes the file it was writing. Safe from any
/// thread, like vistara_session_wake().
void vistara_session_cancel_fetch(vistara_session *session);

/// How the last fetch is doing. Safe from any thread.
void vistara_session_read_fetch(vistara_session *session, vistara_fetch_status *status);

/// The packed file list ([MS-RDPECLIP] 2.2.5.2.3) for `files`, as the remote
/// computer receives it, or NULL. Free it with free(). For tests.
uint8_t *_Nullable vistara_file_list_encode(const vistara_local_file *_Nullable files, size_t count,
                                            size_t *length);

// MARK: Printing

/// The documents the remote computer prints, each written to a file in one
/// folder while it arrives, and kept until handed over.
typedef struct vistara_print_spool vistara_print_spool;

typedef enum {
    /// A PDF, in a file of the spool's folder that the taker now owns.
    VISTARA_PRINTED_PDF = 0,
    /// Something else, which was removed: only its size is told.
    VISTARA_PRINTED_NOT_PDF = 1,
    /// Larger than the limit: cut off there and removed.
    VISTARA_PRINTED_TOO_LARGE = 2,
} vistara_printed_kind;

typedef struct {
    vistara_printed_kind kind;
    /// The PDF's path; NULL for the other kinds.
    char *_Nullable path;
    /// How many bytes arrived, up to the limit.
    uint64_t size;
} vistara_printed_document;

/// A spool writing into `folder`, which is created if needed, for documents
/// of at most `limit` bytes. Safe from several threads.
vistara_print_spool *_Nullable vistara_print_spool_new(const char *folder, uint64_t limit);
/// Removes the documents that are still arriving or not taken.
void vistara_print_spool_free(vistara_print_spool *_Nullable spool);
/// A document starts, is written in parts, and ends, as the remote computer
/// prints it. Writing returns false once it is past the limit.
bool vistara_print_spool_open(vistara_print_spool *spool, uint32_t job);
bool vistara_print_spool_write(vistara_print_spool *spool, uint32_t job, const uint8_t *data, size_t length);
void vistara_print_spool_close(vistara_print_spool *spool, uint32_t job);
/// The documents that ended since the last call, in order. Free the list
/// with vistara_printed_documents_free(); a PDF's file is the caller's.
bool vistara_print_spool_take(vistara_print_spool *spool, vistara_printed_document *_Nullable *_Nonnull documents,
                              size_t *count);
void vistara_printed_documents_free(vistara_printed_document *_Nullable documents, size_t count);

/// What the remote computer printed since the last call, as vistara_print_spool_take().
bool vistara_session_take_printed(vistara_session *session,
                                  vistara_printed_document *_Nullable *_Nonnull documents, size_t *count);

/// Reads a packed file list as one from the remote computer is read. For tests.
bool vistara_file_list_decode(const uint8_t *data, size_t length, vistara_remote_file *_Nullable *_Nonnull files,
                              size_t *count);

/// What the sound channel did, for tests and diagnostics.
typedef struct {
    /// Whether the sound channel was loaded, which it is only for play_audio_here.
    bool channel_loaded;
    /// Audio frames the server sent, and how many of them were not played
    /// because the output was missing or behind.
    uint64_t frames_received;
    uint64_t frames_dropped;
    /// The format the server and this Mac agreed on, once sound has started.
    uint32_t sample_rate;
    uint32_t channels;
    /// How often an output was made: once, and again for each change of the
    /// default output. Zero on a Mac where none can be made.
    uint32_t outputs_opened;
    /// How often the default output changed while sound was playing.
    uint32_t output_changes;
    /// Whether the output is playing. A Mac without any output never does.
    bool output_running;
} vistara_audio_status;

/// Reads what the sound channel did.
void vistara_session_read_audio(vistara_session *session, vistara_audio_status *status);

/// What the smart card device did. For logs and tests: counts only, never a
/// reader's name or a card's data.
typedef struct {
    /// Whether the connection offered smart cards.
    bool offered;
    /// Whether the smart card device is there now.
    bool device_loaded;
    /// Requests the remote computer sent to the device.
    uint64_t requests;
    /// How many times it listed the readers, and how many the last list had.
    uint32_t reader_lists;
    uint32_t readers_listed;
} vistara_smart_card_status;

/// Reads what the smart card device did.
void vistara_session_read_smart_cards(vistara_session *session, vistara_smart_card_status *status);

/// Requests the remote computer made to change a read-only shared folder,
/// which were refused, in all sessions. For tests.
uint64_t vistara_drive_refused_count(void);

/// Makes every session's sound output act as if the user had picked another
/// default output, within half a second. For tests: CI machines have no
/// outputs to switch between.
void vistara_audio_pretend_output_changed(void);

/// The settings a connection attempt handed to FreeRDP, read back from it.
/// For tests: the mapping from Vistara's options is checked against
/// FreeRDP's own values.
typedef struct {
    bool nla;
    bool tls;
    bool rdp;
    uint16_t tls_min_version;
    uint32_t tls_security_level;
    bool remote_console_audio;
    bool audio_playback;
    uint32_t desktop_scale_factor;
    uint32_t keyboard_layout;
    uint32_t keyboard_type;
    // The gateway.
    bool gateway_enabled;
    uint32_t gateway_usage_method;
    bool gateway_bypass_local;
    bool gateway_http_transport;
    bool gateway_websockets;
    bool gateway_rpc_transport;
    bool gateway_udp_transport;
    bool gateway_same_credentials;
    uint32_t gateway_port;
    /// Whether the device redirection channel is used.
    bool device_redirection;
    /// Whether smart cards are offered, and whether FreeRDP emulates the card.
    bool redirect_smart_cards;
    bool smart_card_emulation;
} vistara_security_settings;

void vistara_session_read_settings(const vistara_session *session, vistara_security_settings *settings);

/// Whether the connection goes through a gateway and never got past it: no
/// certificate but the gateway's was seen. What went wrong was then the
/// gateway's.
bool vistara_session_failed_at_gateway(const vistara_session *session);

/// FreeRDP's code for the last error: the class in the upper 16 bits (1 for
/// errors the server reported, 2 for connection errors), the error below.
uint32_t vistara_session_last_error_code(const vistara_session *session);

/// Why the last TCP connection attempt failed, as an errno value
/// (ECONNREFUSED, ETIMEDOUT, EHOSTUNREACH, ...), or 0 when unknown. FreeRDP
/// reports a refused and an unanswered connection alike; this tells them
/// apart. Learning it may cost one short extra connection attempt.
int32_t vistara_session_last_os_error(const vistara_session *session);

/// Tries one TCP connection and returns how it failed, as above. For tests.
int32_t vistara_probe_connection(const char *hostname, uint16_t port, int32_t timeout_ms);

/// FreeRDP's name and English description for an error code. Static storage.
const char *vistara_error_name(uint32_t code);
const char *vistara_error_description(uint32_t code);

/// Waits up to timeout_ms for network activity and processes it. Returns
/// false once the session is disconnected.
bool vistara_session_poll(vistara_session *session, uint32_t timeout_ms);

/// Makes a running vistara_session_poll() return early, for example because
/// input is waiting to be sent. Like vistara_session_abort(), this only
/// signals an event and may be called from another thread, as long as the
/// session is not destroyed concurrently.
void vistara_session_wake(vistara_session *session);

/// Whether the server is done activating the connection, which it does after
/// connecting and again whenever it resizes the desktop. Input sent before
/// that is lost: FreeRDP drops it without an error, and so may the server.
bool vistara_session_is_settled(const vistara_session *session);

/// Sends a key press or release as an RDP scancode. `extended` selects the
/// extended (E0) variant of the code, as for the arrow keys. Returns false
/// when not connected or when sending failed.
bool vistara_session_send_key(vistara_session *session, uint8_t code, bool extended, bool down);

/// Tells the server the state of the lock keys. The server also treats all
/// keys as released, so this is sent when the keyboard focus returns.
bool vistara_session_send_lock_state(vistara_session *session, bool caps_lock, bool num_lock,
                                     bool scroll_lock);

/// Asks the server to change the desktop to `width` x `height` pixels, shown
/// at `scale_percent` (100 for standard displays, 200 for Retina). The server
/// answers by resizing the framebuffer, which vistara_session_take_dirty()
/// then reports as changed.
///
/// Display control becomes available shortly after connecting. A request made
/// before that is kept and sent by vistara_session_poll() once it can be;
/// a newer request replaces one that is still waiting. A server without
/// display control never answers, and the desktop keeps its size. Returns
/// false only when not connected.
bool vistara_session_request_size(vistara_session *session, uint32_t width, uint32_t height,
                                  uint32_t scale_percent);

/// Asks the server for a layout of several monitors, as
/// vistara_session_request_size() asks for one size; the same waiting and
/// replacing apply, and either replaces the other. The framebuffer becomes
/// the monitors' bounding box. At most VISTARA_MAX_MONITORS are used, and
/// exactly one should be primary, at the origin. Returns false only when not
/// connected.
bool vistara_session_request_layout(vistara_session *session, const vistara_monitor *monitors, size_t count);

/// Whether the server sends the screen ([MS-RDPBCGR] 2.2.11.3, Suppress
/// Output). False while nobody can see the session; true asks for the whole
/// desktop again. A request made before the connection is fully active is
/// kept and sent by vistara_session_poll() once it is; a newer one replaces
/// it. Returns false, sending nothing, when the server did not say it
/// supports this, or the session is not connected.
bool vistara_session_set_display_updates(vistara_session *session, bool allowed);

/// Moves the pointer to a position in framebuffer pixels.
bool vistara_session_send_pointer_move(vistara_session *session, uint16_t x, uint16_t y);

/// Presses or releases a mouse button at a position. `button` is 0 for left,
/// 1 for right, 2 for middle, 3 for back, and 4 for forward. Back and forward
/// are ignored by servers that do not support them.
bool vistara_session_send_pointer_button(vistara_session *session, uint8_t button, bool down,
                                         uint16_t x, uint16_t y);

/// Turns the wheel at a position. `rotation` is in wheel units, 120 for one
/// notch, positive for up or right, and is limited to -255...255. Horizontal
/// turns are ignored by servers that do not support them.
bool vistara_session_send_wheel(vistara_session *session, bool horizontal, int16_t rotation,
                                uint16_t x, uint16_t y);

typedef enum {
    /// The system's standard arrow.
    VISTARA_CURSOR_DEFAULT = 0,
    VISTARA_CURSOR_HIDDEN = 1,
    VISTARA_CURSOR_IMAGE = 2,
} vistara_cursor_kind;

/// The cursor the server wants shown.
typedef struct {
    vistara_cursor_kind kind;
    /// For VISTARA_CURSOR_IMAGE: size, hot spot, and `width * height` pixels
    /// of 32-bit BGRA with straight alpha, top row first. The pixels stay
    /// valid until the next vistara_session_poll() or the session's end.
    uint32_t width;
    uint32_t height;
    uint32_t hotspot_x;
    uint32_t hotspot_y;
    const uint8_t *_Nullable pixels;
} vistara_cursor;

/// Reports the cursor if it changed since the last call. Returns false when
/// it did not.
bool vistara_session_take_cursor(vistara_session *session, vistara_cursor *cursor);

/// Framebuffer geometry and pixels (32-bit BGRA, rows of `stride` bytes).
/// Valid while connected; the buffer may move when the desktop is resized.
uint32_t vistara_session_width(const vistara_session *session);
uint32_t vistara_session_height(const vistara_session *session);
uint32_t vistara_session_stride(const vistara_session *session);
const uint8_t *_Nullable vistara_session_framebuffer(const vistara_session *session);

/// A rectangle in framebuffer pixels, origin at the top left.
typedef struct {
    int32_t x;
    int32_t y;
    int32_t width;
    int32_t height;
} vistara_rect;

/// Reports the area that changed since the last call, as one rectangle that
/// lies inside the framebuffer, and resets it. Returns false when nothing
/// changed. A desktop resize marks the whole framebuffer.
bool vistara_session_take_dirty(vistara_session *session, vistara_rect *rect);

/// Number of paint cycles that changed the framebuffer since connecting.
uint64_t vistara_session_paint_count(const vistara_session *session);

/// Disconnects. Does nothing if not connected.
void vistara_session_disconnect(vistara_session *session);

// MARK: RemoteApp

/// One window of a remote program, as the remote computer last described it
/// ([MS-RDPERP] 2.2.1.3.1). Positions are desktop pixels.
typedef struct {
    uint32_t id;
    /// The window it belongs to, such as a menu's or a dialog's, or 0.
    uint32_t owner_id;
    /// Windows' window styles (WS_*) and extended styles (WS_EX_*).
    uint32_t style;
    uint32_t extended_style;
    /// Windows' show state: 0 hidden, 2 minimized, 3 maximized, 5 shown.
    uint32_t show_state;
    /// The title as UTF-8, or NULL when none was sent.
    char *_Nullable title;
    /// The window's frame, its own title bar and edges included.
    int32_t x;
    int32_t y;
    uint32_t width;
    uint32_t height;
    /// The parts of it that show, relative to (visible_x, visible_y); none
    /// sent means all of the frame.
    int32_t visible_x;
    int32_t visible_y;
    vistara_rect *_Nullable visible_rects;
    size_t visible_rect_count;
    /// Its largest icon so far: icon_width x icon_height pixels of 32-bit
    /// BGRA with straight alpha, top row first, or NULL.
    uint32_t icon_width;
    uint32_t icon_height;
    uint8_t *_Nullable icon_pixels;
    /// Gone. The other fields are as last described.
    bool deleted;
} vistara_remote_window;

/// The windows that changed since the last call, each as it is now, and those
/// deleted, once. Free the list with vistara_remote_windows_free().
bool vistara_session_take_remote_windows(vistara_session *session,
                                         vistara_remote_window *_Nullable *_Nonnull windows, size_t *count);
void vistara_remote_windows_free(vistara_remote_window *_Nullable windows, size_t count);

typedef enum {
    /// The remote computer answered a program's start: `code` is
    /// [MS-RDPERP]'s execResult, 0 when it started.
    VISTARA_REMOTE_APP_STARTED = 0,
    /// The remote computer began moving or resizing a window for the user,
    /// at (x, y), as when its title bar is dragged: `code` is the WMSZ_* kind,
    /// 9 for a move.
    VISTARA_REMOTE_APP_MOVE_SIZE_BEGAN = 1,
    /// It ended that, with the window at (x, y).
    VISTARA_REMOTE_APP_MOVE_SIZE_ENDED = 2,
    /// How large a window may be: maximized at (x, y), width x height, and
    /// dragged between min and max.
    VISTARA_REMOTE_APP_SIZE_LIMITS = 3,
} vistara_remote_app_event_kind;

typedef struct {
    vistara_remote_app_event_kind kind;
    uint32_t window_id;
    uint32_t code;
    int32_t x;
    int32_t y;
    int32_t width;
    int32_t height;
    int32_t min_width;
    int32_t min_height;
    int32_t max_width;
    int32_t max_height;
} vistara_remote_app_event;

/// What the RAIL channel said since the last call, in order. Free the list
/// with free().
bool vistara_session_take_remote_app_events(vistara_session *session,
                                            vistara_remote_app_event *_Nullable *_Nonnull events, size_t *count);

/// Starts another program in this session. Returns false when the session
/// shows the desktop, or the first program has not been started yet.
bool vistara_session_start_program(vistara_session *session, const char *program,
                                   const char *_Nullable arguments);

/// Tells the remote computer a window became, or stopped being, the one in front.
bool vistara_session_activate_window(vistara_session *session, uint32_t window_id, bool active);

/// Tells the remote computer where this Mac put a window: its new frame.
bool vistara_session_move_window(vistara_session *session, uint32_t window_id, vistara_rect frame);

/// What a window's buttons and menu do ([MS-RDPERP] 2.2.2.6.1).
typedef enum {
    VISTARA_WINDOW_MINIMIZE = 0xF020,
    VISTARA_WINDOW_MAXIMIZE = 0xF030,
    VISTARA_WINDOW_CLOSE = 0xF060,
    VISTARA_WINDOW_RESTORE = 0xF120,
} vistara_window_command;

bool vistara_session_window_command(vistara_session *session, uint32_t window_id, vistara_window_command command);

/// The part of the desktop a maximized window fills: without the menu bar
/// and the Dock.
bool vistara_session_set_work_area(vistara_session *session, vistara_rect area);

/// A session's RemoteApp state on its own. For tests: window orders are
/// applied as the session applies them.
typedef struct vistara_remote_app vistara_remote_app;

vistara_remote_app *_Nullable vistara_remote_app_new(void);
void vistara_remote_app_free(vistara_remote_app *_Nullable app);

/// Which fields of a window order are present, for vistara_remote_app_apply().
typedef enum {
    VISTARA_WINDOW_FIELD_OWNER = 1 << 0,
    VISTARA_WINDOW_FIELD_STYLE = 1 << 1,
    VISTARA_WINDOW_FIELD_SHOW = 1 << 2,
    VISTARA_WINDOW_FIELD_TITLE = 1 << 3,
    VISTARA_WINDOW_FIELD_OFFSET = 1 << 4,
    VISTARA_WINDOW_FIELD_SIZE = 1 << 5,
    VISTARA_WINDOW_FIELD_VISIBLE_OFFSET = 1 << 6,
    VISTARA_WINDOW_FIELD_VISIBILITY = 1 << 7,
    /// The window is new.
    VISTARA_WINDOW_FIELD_NEW = 1 << 8,
} vistara_window_fields;

/// Applies a window order with the given fields, taken from `values`.
void vistara_remote_app_apply(vistara_remote_app *app, uint32_t window_id, uint32_t fields,
                              const vistara_remote_window *values);
/// Applies an icon of `width` x `height` pixels, 32 bits each, bottom row
/// first, as the remote computer sends one.
void vistara_remote_app_apply_icon(vistara_remote_app *app, uint32_t window_id, uint32_t width, uint32_t height,
                                   const uint8_t *pixels);
void vistara_remote_app_delete(vistara_remote_app *app, uint32_t window_id);
bool vistara_remote_app_take_windows(vistara_remote_app *app, vistara_remote_window *_Nullable *_Nonnull windows,
                                     size_t *count);

#if __has_feature(nullability)
#pragma clang assume_nonnull end
#endif

#endif
