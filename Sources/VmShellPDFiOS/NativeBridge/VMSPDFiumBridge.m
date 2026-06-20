#import "VMSPDFiumBridge.h"

#import <CoreGraphics/CoreGraphics.h>

@implementation VMSPDFiumBridge

+ (NSString *)versionString
{
    return @"PDFium";
}

+ (NSNumber *)pageCountForDocumentAtPath:(NSString *)path
                                password:(NSString *)password
                                   error:(NSError * _Nullable __autoreleasing *)error
{
    (void)password;
    NSURL *url = [NSURL fileURLWithPath:path];
    CGPDFDocumentRef document = CGPDFDocumentCreateWithURL((CFURLRef)url);
    if (document == NULL) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"VmShellPDF.PDFium"
                                         code:-1
                                     userInfo:@{
                                         NSLocalizedDescriptionKey:
                                             [NSString stringWithFormat:@"The simulator PDF runtime could not open %@.",
                                                                        path.lastPathComponent]
                                     }];
        }
        return nil;
    }
    size_t pageCount = CGPDFDocumentGetNumberOfPages(document);
    CGPDFDocumentRelease(document);
    return @(pageCount);
}

@end
