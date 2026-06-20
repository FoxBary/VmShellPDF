#import "VMSQPDFBridge.h"

#include <qpdf/qpdf-c.h>
#include <qpdf/qpdfjob-c.h>

@implementation VMSQPDFBridge

+ (NSString *)versionString
{
    return [NSString stringWithUTF8String:qpdf_get_qpdf_version()];
}

+ (BOOL)validateDocumentAtPath:(NSString *)path error:(NSError * _Nullable __autoreleasing *)error
{
    qpdf_data handle = qpdf_init();
    qpdf_silence_errors(handle);
    qpdf_set_suppress_warnings(handle, QPDF_TRUE);

    int readResult = qpdf_read(handle, path.fileSystemRepresentation, NULL);
    if (readResult & QPDF_ERRORS || qpdf_has_error(handle)) {
        if (error != NULL) {
            qpdf_error qerr = qpdf_get_error(handle);
            NSString *message = qerr != NULL
                ? [NSString stringWithUTF8String:qpdf_get_error_full_text(handle, qerr)]
                : [NSString stringWithFormat:@"qpdf could not read %@.", path.lastPathComponent];
            *error = [NSError errorWithDomain:@"VmShellPDF.qpdf"
                                         code:readResult
                                     userInfo:@{NSLocalizedDescriptionKey: message}];
        }
        qpdf_cleanup(&handle);
        return NO;
    }

    int checkResult = qpdf_check_pdf(handle);
    BOOL success = ((checkResult & QPDF_ERRORS) == 0) && !qpdf_has_error(handle);
    if (!success && error != NULL) {
        qpdf_error qerr = qpdf_get_error(handle);
        NSString *message = qerr != NULL
            ? [NSString stringWithUTF8String:qpdf_get_error_full_text(handle, qerr)]
            : [NSString stringWithFormat:@"qpdf validation failed for %@.", path.lastPathComponent];
        *error = [NSError errorWithDomain:@"VmShellPDF.qpdf"
                                     code:checkResult
                                 userInfo:@{NSLocalizedDescriptionKey: message}];
    }

    qpdf_cleanup(&handle);
    return success;
}

+ (BOOL)linearizeDocumentAtPath:(NSString *)inputPath
                     outputPath:(NSString *)outputPath
                          error:(NSError * _Nullable __autoreleasing *)error
{
    const char *argv[] = {
        "qpdf",
        "--linearize",
        inputPath.fileSystemRepresentation,
        outputPath.fileSystemRepresentation,
        NULL
    };

    int result = qpdfjob_run_from_argv(argv);
    if (result != 0) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"VmShellPDF.qpdf"
                                         code:result
                                     userInfo:@{
                                         NSLocalizedDescriptionKey:
                                             [NSString stringWithFormat:@"qpdf could not linearize %@.",
                                                                        inputPath.lastPathComponent]
                                     }];
        }
        return NO;
    }
    return YES;
}

@end
