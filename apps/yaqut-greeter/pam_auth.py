# ============================================================
#  Yaqut OS — مصادقة PAM عبر ctypes
#  لا تحتاج python3-pam: نتحدّث إلى libpam مباشرة.
# ============================================================
import ctypes
import ctypes.util

PAM_SUCCESS = 0
PAM_OPEN_ERR = 1
PAM_BUF_ERR = 5
PAM_AUTH_ERR = 7
PAM_CONV_ERR = 19
PAM_PROMPT_ECHO_OFF = 1
PAM_PROMPT_ECHO_ON = 2
PAM_ERROR_MSG = 3
PAM_TEXT_INFO = 4

libc = ctypes.CDLL(None, use_errno=True)
libc.calloc.restype = ctypes.c_void_p
libc.calloc.argtypes = [ctypes.c_size_t, ctypes.c_size_t]
libc.malloc.restype = ctypes.c_void_p
libc.malloc.argtypes = [ctypes.c_size_t]


class PamMessage(ctypes.Structure):
    _fields_ = [("msg_style", ctypes.c_int), ("msg", ctypes.c_char_p)]


class PamResponse(ctypes.Structure):
    _fields_ = [("resp", ctypes.c_char_p), ("resp_retcode", ctypes.c_int)]


CONV_FUNC = ctypes.CFUNCTYPE(
    ctypes.c_int,
    ctypes.c_int,
    ctypes.POINTER(ctypes.POINTER(PamMessage)),
    ctypes.POINTER(ctypes.POINTER(PamResponse)),
    ctypes.c_void_p,
)


class PamConversation(ctypes.Structure):
    _fields_ = [("conv", CONV_FUNC), ("appdata_ptr", ctypes.c_void_p)]


_lib = None


def _pam():
    global _lib
    if _lib is not None:
        return _lib

    candidates = [ctypes.util.find_library("pam"), "libpam.so.0", "libpam.so"]
    last_error = None
    lib = None
    for name in candidates:
        if not name:
            continue
        try:
            lib = ctypes.CDLL(name)
            break
        except OSError as exc:  # noqa: PERF203
            last_error = exc
    if lib is None:
        raise OSError(f"libpam not found: {last_error}")

    lib.pam_start.restype = ctypes.c_int
    lib.pam_start.argtypes = [
        ctypes.c_char_p,
        ctypes.c_char_p,
        ctypes.POINTER(PamConversation),
        ctypes.POINTER(ctypes.c_void_p),
    ]
    lib.pam_authenticate.restype = ctypes.c_int
    lib.pam_authenticate.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.pam_acct_mgmt.restype = ctypes.c_int
    lib.pam_acct_mgmt.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.pam_end.restype = ctypes.c_int
    lib.pam_end.argtypes = [ctypes.c_void_p, ctypes.c_int]
    lib.pam_strerror.restype = ctypes.c_char_p
    lib.pam_strerror.argtypes = [ctypes.c_void_p, ctypes.c_int]

    _lib = lib
    return lib


def _make_conversation(username, password):
    @CONV_FUNC
    def conv(num_msg, msg, resp, appdata):  # noqa: ARG001
        try:
            reply = libc.calloc(int(num_msg), ctypes.sizeof(PamResponse))
            if not reply:
                return PAM_BUF_ERR
            rows = ctypes.cast(reply, ctypes.POINTER(PamResponse))
            for i in range(int(num_msg)):
                style = msg[0][i].msg_style
                rows[i].resp_retcode = 0
                rows[i].resp = None
                if style in (PAM_PROMPT_ECHO_OFF, PAM_PROMPT_ECHO_ON):
                    text = password if style == PAM_PROMPT_ECHO_OFF else username
                    data = text.encode("utf-8") + b"\0"
                    ptr = libc.malloc(len(data))
                    if not ptr:
                        return PAM_BUF_ERR
                    ctypes.memmove(ptr, data, len(data))
                    rows[i].resp = ctypes.cast(ptr, ctypes.c_char_p)
            resp[0] = rows
            return PAM_SUCCESS
        except Exception:  # noqa: BLE001 - لا نسمح بتسريب استثناء إلى C
            return PAM_CONV_ERR

    return conv


def authenticate(username, password, service="login"):
    """يتحقق من كلمة مرور المستخدم. يرجع (ok: bool, message: str)."""
    if not username or not username.strip():
        return False, "empty username"

    ok, message = _authenticate_once(username, password, service)
    if not ok and service != "login" and "pam_start" in message:
        # خدمة غير مثبّتة (تشغيل من المصدر): ارجع إلى خدمة login القياسية
        ok, message = _authenticate_once(username, password, "login")
    return ok, message


def _authenticate_once(username, password, service):
    lib = _pam()
    conv = _make_conversation(username, password)
    conversation = PamConversation(conv, None)
    handle = ctypes.c_void_p()

    rc = lib.pam_start(
        service.encode(), username.encode(),
        ctypes.byref(conversation), ctypes.byref(handle),
    )
    if rc != PAM_SUCCESS:
        return False, f"pam_start: {lib.pam_strerror(handle, rc).decode(errors='replace')}"

    status = rc
    try:
        status = lib.pam_authenticate(handle, 0)
        if status != PAM_SUCCESS:
            return False, lib.pam_strerror(handle, status).decode(errors="replace") or f"auth error {status}"
        status = lib.pam_acct_mgmt(handle, 0)
        if status != PAM_SUCCESS:
            return False, lib.pam_strerror(handle, status).decode(errors="replace") or f"account error {status}"
        return True, ""
    finally:
        lib.pam_end(handle, status)
