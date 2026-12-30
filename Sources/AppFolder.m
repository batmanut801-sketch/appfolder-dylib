// AppFolder.m
// Unsigned arm64 iOS dylib for sideloaded apps.
// On load it creates the app's Documents folder, a subfolder named after the
// app (or "Files"), and a small sample.txt marker file. It writes log lines
// with the [AppFolder] prefix and appends them to Documents/AppFolder.log.
// It uses only public Foundation APIs and hooks nothing in the app.

#import <Foundation/Foundation.h>

static NSString *AFSanitizeFolderName(NSString *name) {
    if (name.length == 0) {
        return nil;
    }
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|\r\n\t"];
    NSMutableString *clean = [name mutableCopy];
    [clean replaceOccurrencesOfString:@".." withString:@"." options:0 range:NSMakeRange(0, clean.length)];
    NSArray *parts = [clean componentsSeparatedByCharactersInSet:bad];
    clean = [[parts componentsJoinedByString:@"_"] mutableCopy];
    NSString *trimmed = [clean stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([trimmed hasPrefix:@"."] && trimmed.length > 0) {
        trimmed = [trimmed substringFromIndex:1];
    }
    if (trimmed.length == 0 || [trimmed isEqualToString:@"Documents"]) {
        return nil;
    }
    if (trimmed.length > 64) {
        trimmed = [trimmed substringToIndex:64];
    }
    return trimmed;
}

static void AFAppendLog(NSString *logPath, NSString *line) {
    NSString *entry = [line stringByAppendingString:@"\n"];
    NSLog(@"%@", line);
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:logPath]) {
        [entry writeToFile:logPath atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        return;
    }
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:logPath];
    if (handle == nil) {
        return;
    }
    @try {
        [handle seekToEndOfFile];
        [handle writeData:[entry dataUsingEncoding:NSUTF8StringEncoding]];
        [handle closeFile];
    } @catch (__unused NSException *exception) {
        [handle closeFile];
    }
}

__attribute__((constructor))
static void AppFolderInit(void) {
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSBundle *bundle = [NSBundle mainBundle];
        NSError *error = nil;

        NSString *displayName = [bundle objectForInfoDictionaryKey:@"CFBundleDisplayName"];
        if (displayName.length == 0) {
            displayName = [bundle objectForInfoDictionaryKey:@"CFBundleName"];
        }
        NSString *folderName = AFSanitizeFolderName(displayName) ?: @"Files";

        NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        if (documents.length == 0) {
            documents = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
        }
        BOOL documentsExisted = [fm fileExistsAtPath:documents];
        BOOL docsOK = [fm createDirectoryAtPath:documents withIntermediateDirectories:YES attributes:nil error:&error];
        if (!docsOK && !documentsExisted) {
            NSLog(@"[AppFolder] loaded, could not create Documents: %@ (%@)", documents, error.localizedDescription);
            return;
        }

        NSString *folder = [documents stringByAppendingPathComponent:folderName];
        BOOL folderExisted = [fm fileExistsAtPath:folder];
        BOOL folderOK = [fm createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:&error];
        if (!folderOK && !folderExisted) {
            NSLog(@"[AppFolder] loaded, could not create folder: %@ (%@)", folder, error.localizedDescription);
            return;
        }

        NSString *marker = [folder stringByAppendingPathComponent:@"sample.txt"];
        BOOL markerCreated = NO;
        if (![fm fileExistsAtPath:marker]) {
            NSString *markerText = @"This folder was created by AppFolder.dylib. Drop files for the app here.\n";
            markerCreated = [markerText writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:&error];
            if (!markerCreated) {
                NSLog(@"[AppFolder] could not write marker %@: %@", marker, error.localizedDescription);
            }
        }

        NSString *logPath = [documents stringByAppendingPathComponent:@"AppFolder.log"];
        AFAppendLog(logPath, [NSString stringWithFormat:@"[AppFolder] loaded bundle=%@", bundle.bundleIdentifier ?: @"?"]);
        AFAppendLog(logPath, [NSString stringWithFormat:@"[AppFolder] Documents %@ (%@)", docsOK ? @"ready" : @"exists", documents]);
        AFAppendLog(logPath, [NSString stringWithFormat:@"[AppFolder] folder %@ at %@", folderExisted ? @"existed" : @"created", folder]);
        AFAppendLog(logPath, [NSString stringWithFormat:@"[AppFolder] marker %@ at %@", markerCreated ? @"created" : (([fm fileExistsAtPath:marker]) ? @"existed" : @"failed"), marker]);
        AFAppendLog(logPath, [NSString stringWithFormat:@"[AppFolder] log file at %@", logPath]);
    }
}
