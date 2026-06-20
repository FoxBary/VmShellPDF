#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface VMSPDFiumBridge : NSObject

+ (NSString *)versionString;
+ (nullable NSNumber *)pageCountForDocumentAtPath:(NSString *)path
                                         password:(nullable NSString *)password
                                            error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
