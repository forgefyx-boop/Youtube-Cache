#import "YTPythonRunner.h"
#include <Python/Python.h>
#include <stdlib.h>

static BOOL gStarted = NO;

static const char *kHelper = R"PY(
import json, os
import yt_dlp
from yt_dlp.utils import DownloadError

url = os.environ.get('YTDLP_URL', '')
outtmpl = os.environ.get('YTDLP_OUTTMPL', '%(title)s [%(id)s].%(ext)s')
progress_path = os.environ.get('YTDLP_PROGRESS_PATH', '')
cancel_path = os.environ.get('YTDLP_CANCEL_PATH', '')
fmt = os.environ.get('YTDLP_FORMAT', 'best[ext=mp4]')
_videofinder_ytdlp_rc = 3

def emit(payload):
    try:
        with open(progress_path, 'a', encoding='utf-8') as f:
            f.write(json.dumps(payload, ensure_ascii=False) + '\n')
    except Exception:
        pass

def hook(d):
    status = d.get('_percent_str') or d.get('status') or ''
    percent = d.get('_percent_float')
    if percent is None:
        total = d.get('total_bytes') or d.get('total_bytes_estimate') or 0
        downloaded = d.get('downloaded_bytes') or 0
        percent = (downloaded / total * 100.0) if total else None
    speed = d.get('_speed_str') or ''
    eta = d.get('_eta_str') or ''
    emit({'status': d.get('status'), 'percent': percent, 'label': status,
          'speed': speed, 'eta': eta, 'filename': d.get('filename')})
    if cancel_path and os.path.exists(cancel_path):
        raise DownloadError('Download cancelled by user')

opts = {
    'format': fmt,
    'outtmpl': outtmpl,
    'noplaylist': True,
    'quiet': True,
    'no_warnings': True,
    'progress_hooks': [hook],
    'retries': 3,
    'fragment_retries': 3,
    'continuedl': True,
}
try:
    with yt_dlp.YoutubeDL(opts) as ydl:
        _videofinder_ytdlp_rc = int(ydl.download([url]))
    emit({'status': 'postprocess', 'percent': 100.0, 'label': 'Finalizing'})
except BaseException as exc:
    emit({'status': 'error', 'label': str(exc)})
    _videofinder_ytdlp_rc = 3
)PY";

@implementation YTPythonRunner

+ (BOOL)isStarted {
    return gStarted;
}

+ (BOOL)startWithPythonHome:(NSString *)pythonHome resourcePath:(NSString *)resourcePath error:(NSError **)error {
    if (gStarted) return YES;
    if (pythonHome.length == 0 || resourcePath.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"YtDlpPlugin" code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"Python runtime resources are missing."}];
        }
        return NO;
    }

    setenv("PYTHONHOME", pythonHome.fileSystemRepresentation, 1);
    setenv("PYTHONPATH", resourcePath.fileSystemRepresentation, 1);
    setenv("PYTHONDONTWRITEBYTECODE", "1", 1);
    NSString *caBundle = [resourcePath stringByAppendingPathComponent:@"certifi/cacert.pem"];
    if ([[NSFileManager defaultManager] fileExistsAtPath:caBundle]) {
        setenv("SSL_CERT_FILE", caBundle.fileSystemRepresentation, 1);
        setenv("REQUESTS_CA_BUNDLE", caBundle.fileSystemRepresentation, 1);
    }

    Py_Initialize();
    gStarted = (Py_IsInitialized() == 1);
    if (gStarted) {
        // Release the initialization thread's GIL. Each later call acquires it safely.
        PyEval_SaveThread();
    } else if (error) {
        *error = [NSError errorWithDomain:@"YtDlpPlugin" code:2
                                 userInfo:@{NSLocalizedDescriptionKey: @"Py_Initialize failed."}];
    }
    return gStarted;
}

+ (int)runYtDlpWithURL:(NSString *)url
           outTemplate:(NSString *)outTemplate
           progressPath:(NSString *)progressPath
             cancelPath:(NSString *)cancelPath
                 format:(NSString *)format {
    if (!gStarted) return 90;

    setenv("YTDLP_URL", url.fileSystemRepresentation ?: "", 1);
    setenv("YTDLP_OUTTMPL", outTemplate.fileSystemRepresentation ?: "%(title)s [%(id)s].%(ext)s", 1);
    setenv("YTDLP_PROGRESS_PATH", progressPath.fileSystemRepresentation ?: "", 1);
    setenv("YTDLP_CANCEL_PATH", cancelPath.fileSystemRepresentation ?: "", 1);
    setenv("YTDLP_FORMAT", format.fileSystemRepresentation ?: "best[ext=mp4]", 1);

    [[NSFileManager defaultManager] removeItemAtPath:progressPath error:nil];
    // Do not remove cancelPath here: Cancel can be pressed before Python starts.

    PyGILState_STATE gilState = PyGILState_Ensure();
    int executionResult = PyRun_SimpleString(kHelper);
    int result = (executionResult == 0) ? 0 : 3;

    PyObject *mainModule = PyImport_AddModule("__main__");
    if (mainModule != NULL) {
        PyObject *globals = PyModule_GetDict(mainModule);
        PyObject *resultObject = PyDict_GetItemString(globals, "_videofinder_ytdlp_rc");
        if (resultObject != NULL && PyLong_Check(resultObject)) {
            long value = PyLong_AsLong(resultObject);
            if (!PyErr_Occurred()) result = (int)value;
            else PyErr_Clear();
        }
    }
    if (PyErr_Occurred()) PyErr_Print();
    PyGILState_Release(gilState);
    return result;
}

@end
