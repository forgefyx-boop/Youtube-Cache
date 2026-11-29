#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface YTPythonRunner : NSObject
+ (BOOL)startWithPythonHome:(NSString *)pythonHome resourcePath:(NSString *)resourcePath error:(NSError **)error;
+ (BOOL)isStarted;
+ (int)runYtDlpWithURL:(NSString *)url outTemplate:(NSString *)outTemplate progressPath:(NSString *)progressPath cancelPath:(NSString *)cancelPath format:(NSString *)format;
@end

NS_ASSUME_NONNULL_END
