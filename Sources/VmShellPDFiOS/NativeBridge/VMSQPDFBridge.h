#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface VMSQPDFBridge : NSObject

+ (NSString *)versionString;
+ (BOOL)validateDocumentAtPath:(NSString *)path error:(NSError * _Nullable * _Nullable)error;
+ (BOOL)linearizeDocumentAtPath:(NSString *)inputPath
                     outputPath:(NSString *)outputPath
                          error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
