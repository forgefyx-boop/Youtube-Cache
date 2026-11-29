#import "YTPythonRunner.h"
#include <Python.h>
#include <stdlib.h>

static BOOL gStarted = NO;
static NSString *gResourcePath = nil;

static const char *kHelper = R"PY(
import json, os, sys
import yt_dlp
from yt_dlp.utils import DownloadError

url = os.environ.get('YTDLP_URL', '')
outtmpl = os.environ.get('YTDLP_OUTTMPL', '%(title)s [%(id)s].%(ext)s')
progress_path = os.environ.get('YTDLP_PROGRESS_PATH', '')
cancel_path = os.environ.get('YTDLP_CANCEL_PATH', '')
fmt = os.environ.get('YTDLP_FORMAT', 'bestvideo*+bestaudio/best')

def emit(payload):
    try:
        with open(progress_path, 'a', encoding='utf-8') as f:
            f.write(json.dumps(payload) + '\n')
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
    emit({'status': d.get('status'), 'percent': percent, 'label': status, 'speed': speed, 'eta': eta, 'filename': d.get('filename')})
    if cancel_path and os.path.exists(cancel_path):
        raise DownloadError('cancelled')

opts = {
    'format': fmt,
    'outtmpl': outtmpl,
    'noplaylist': True,
    'quiet': True,
    'no_warnings': True,
    'progress_hooks': [hook],
    'merge_output_format': 'mp4',
    'retries': 3,
    'fragment_retries': 3,
    'continuedl': True,
}
try:
    with yt_dlp.YoutubeDL(opts) as ydl:
        rc = ydl.download([url])
    emit({'status': 'postprocess', 'percent': 100.0, 'label': 'finalizing'})
    os._exit(0 if rc == 0 else 2)
except Exception as exc:
    emit({'status': 'error', 'label': str(exc)})
    os._exit(3)
PY";

@implementation YTPythonRunner

+ (BOOL)isStarted { return gStarted; }

+ (BOOL)startWithPythonHome:(NSString *)pythonHome resourcePath:(NSString *)resourcePath error:(NSError **)error {
    if (gStarted) return YES;
    if (pythonHome.length == 0 || resourcePath.length == 0) {
        if (error) *error = [NSError errorWithDomain:@"YtDlpPlugin" code:1 userInfo:@{NSLocalizedDescriptionKey:@"Python runtime resources are missing. Run scripts/prepare_ytdlp_ios.sh before building."}];
        return NO;
    }
    setenv("PYTHONHOME", pythonHome.fileSystemRepresentation, 1);
    setenv("PYTHONPATH", resourcePath.fileSystemRepresentation, 1);
    setenv("PYTHONDONTWRITEBYTECODE", "1", 1);
    Py_Initialize();
    gResourcePath = [resourcePath copy];
    gStarted = Py_IsInitialized() == 1;
    if (!gStarted && error) {
        *error = [NSError errorWithDomain:@"YtDlpPlugin" code:2 userInfo:@{NSLocalizedDescriptionKey:@"Py_Initialize failed"}];
    }
    return gStarted;
}

+ (int)runYtDlpWithURL:(NSString *)url outTemplate:(NSString *)outTemplate progressPath:(NSString *)progressPath cancelPath:(NSString *)cancelPath format:(NSString *)format {
    if (!gStarted) return 90;
    setenv("YTDLP_URL", url.fileSystemRepresentation ?: "", 1);
    setenv("YTDLP_OUTTMPL", outTemplate.fileSystemRepresentation ?: "%(title)s [%(id)s].%(ext)s", 1);
    setenv("YTDLP_PROGRESS_PATH", progressPath.fileSystemRepresentation ?: "", 1);
    setenv("YTDLP_CANCEL_PATH", cancelPath.fileSystemRepresentation ?: "", 1);
    setenv("YTDLP_FORMAT", format.fileSystemRepresentation ?: "bestvideo*+bestaudio/best", 1);
    [[NSFileManager defaultManager] removeItemAtPath:progressPath error:nil];
    [[NSFileManager defaultManager] removeItemAtPath:cancelPath error:nil];
    int rc = PyRun_SimpleString(kHelper);
    return rc;
}
@end
