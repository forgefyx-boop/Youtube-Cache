#import <Foundation/Foundation.h>
#import <Capacitor/Capacitor.h>

CAP_PLUGIN(YtDlpPlugin, "YtDlpPlugin",
           CAP_PLUGIN_METHOD(prepare, CAPPluginMethodPromise);
           CAP_PLUGIN_METHOD(start, CAPPluginMethodPromise);
           CAP_PLUGIN_METHOD(cancel, CAPPluginMethodPromise);
           CAP_PLUGIN_METHOD(library, CAPPluginMethodPromise);
           CAP_PLUGIN_METHOD(remove, CAPPluginMethodPromise);
)
