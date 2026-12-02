#import "LCATHostBridge.h"
#import "LCATCommon.h"
#import <objc/message.h>
#import <objc/runtime.h>

@implementation LCATAppEntry
@end

@implementation LCATScanStats
@end

static NSString *LCATCachedLCVersion = nil;
static NSCache<NSString *, UIImage *> *LCATNativeIconCache = nil;
static dispatch_queue_t LCATIconWorkQueue = nil;

static id LCATSendId(id target, NSString *selectorName) {
    if (!target) return nil;
    SEL sel = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

static BOOL LCATSendBool(id target, NSString *selectorName, BOOL fallback) {
    if (!target) return fallback;
    SEL sel = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:sel]) return fallback;
    return ((BOOL (*)(id, SEL))objc_msgSend)(target, sel);
}

static NSDictionary *LCATReadPlist(NSURL *url) {
    if (!url) return nil;
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfURL:url];
    return [dict isKindOfClass:NSDictionary.class] ? dict : nil;
}

static NSString *LCATSafeString(id val) {
    return [val isKindOfClass:NSString.class] ? (NSString *)val : nil;
}

@implementation LCATHostBridge

+ (void)initialize {
    if (self == [LCATHostBridge class]) {
        LCATNativeIconCache = [NSCache new];
        LCATNativeIconCache.countLimit = 120;
        LCATNativeIconCache.totalCostLimit = 24 * 1024 * 1024;
        LCATIconWorkQueue = dispatch_queue_create("com.lcanimetheme.icons", DISPATCH_QUEUE_SERIAL);
    }
}

+ (BOOL)isLiveContainerHostUI {
    Class defaultsClass = NSUserDefaults.class;
    SEL liveProcSel = NSSelectorFromString(@"isLiveProcess");
    SEL guestIdSel = NSSelectorFromString(@"lcGuestAppId");
    if (![defaultsClass respondsToSelector:liveProcSel] || ![defaultsClass respondsToSelector:guestIdSel]) {
        return NO;
    }
    // Never run in LiveProcess multitask extension
    if (LCATSendBool(defaultsClass, @"isLiveProcess", YES)) return NO;
    // Never run in any Guest application
    if (LCATSendId(defaultsClass, @"lcGuestAppId") != nil) return NO;
    if (LCATSendId(defaultsClass, @"guestAppInfo") != nil) return NO;
    // Never run inside built-in SideStore runtime
    if (LCATSendBool(defaultsClass, @"isSideStore", NO)) return NO;

    NSBundle *hostBundle = LCATSendId(defaultsClass, @"lcMainBundle");
    if (![hostBundle isKindOfClass:NSBundle.class]) return NO;
    if (![hostBundle.bundlePath isEqualToString:NSBundle.mainBundle.bundlePath]) return NO;

    // LiveContainerSwiftUI must be loaded (LCUtils exists)
    if (NSClassFromString(@"LCUtils") == Nil) return NO;

    NSString *ver = LCATSafeString(hostBundle.infoDictionary[@"CFBundleShortVersionString"]);
    LCATCachedLCVersion = ver ?: @"unknown";
    if (ver.length > 0 && LCATCompareVersions(ver, @"3.6.0") == NSOrderedAscending) {
        return NO;
    }
    return YES;
}

+ (NSString *)detectedLiveContainerVersion {
    return LCATCachedLCVersion ?: @"unknown";
}

+ (nullable NSString *)appUrlScheme {
    NSString *scheme = LCATSafeString(LCATSendId(NSClassFromString(@"LCUtils"), @"appUrlScheme"));
    if (scheme.length > 0) return scheme;
    scheme = LCATSafeString(LCATSendId(NSUserDefaults.class, @"lcAppUrlScheme"));
    if (scheme.length > 0) return scheme;
    NSArray *urlTypes = NSBundle.mainBundle.infoDictionary[@"CFBundleURLTypes"];
    if ([urlTypes isKindOfClass:NSArray.class] && urlTypes.count > 0) {
        NSDictionary *first = urlTypes.firstObject;
        NSArray *schemes = [first isKindOfClass:NSDictionary.class] ? first[@"CFBundleURLSchemes"] : nil;
        if ([schemes isKindOfClass:NSArray.class] && schemes.count > 0) {
            return LCATSafeString(schemes.firstObject);
        }
    }
    return nil;
}

+ (BOOL)isSecondaryLiveContainer {
    NSString *scheme = [self appUrlScheme];
    if (scheme.length == 0) return NO;
    return ![scheme.lowercaseString isEqualToString:@"livecontainer"];
}

+ (BOOL)isBuiltInSideStoreAvailable {
    if (LCATSendBool(NSUserDefaults.class, @"sideStoreExist", NO)) return YES;
    NSString *fwPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"Frameworks/SideStoreApp.framework"];
    return [NSFileManager.defaultManager fileExistsAtPath:fwPath];
}

+ (nullable NSUserDefaults *)appGroupDefaults {
    NSString *groupID = LCATSafeString(LCATSendId(NSClassFromString(@"LCSharedUtils"), @"appGroupID"));
    if (groupID.length == 0) return nil;
    return [[NSUserDefaults alloc] initWithSuiteName:groupID];
}

+ (NSString *)localizedMyAppsTitle {
    NSBundle *bundle = LCATSendId(NSUserDefaults.class, @"lcMainBundle") ?: NSBundle.mainBundle;
    NSString *title = [bundle localizedStringForKey:@"lc.appList.myApps" value:@"My Apps" table:nil];
    return title.length > 0 ? title : @"My Apps";
}

+ (NSString *)localizedAppCounterForCount:(NSUInteger)count {
    NSBundle *bundle = LCATSendId(NSUserDefaults.class, @"lcMainBundle") ?: NSBundle.mainBundle;
    NSString *fmt = [bundle localizedStringForKey:@"lc.appList.appCounter %lld" value:@"" table:nil];
    if (fmt.length == 0 || [fmt isEqualToString:@"lc.appList.appCounter %lld"]) {
        fmt = [bundle localizedStringForKey:@"lc.appList.appCounter" value:@"共 %lld 个应用" table:nil];
    }
    if (fmt.length == 0 || ![fmt containsString:@"%"]) {
        return [NSString stringWithFormat:@"共 %lu 个应用", (unsigned long)count];
    }
    return [NSString localizedStringWithFormat:fmt, (long long)count];
}

+ (NSArray<LCATAppEntry *> *)scanInstalledAppsIncludingHidden:(BOOL)includeHidden
                                                   savedOrder:(nullable NSArray<NSString *> *)savedOrder
                                                     statsOut:(LCATScanStats **)statsOut {
    NSFileManager *fm = NSFileManager.defaultManager;
    LCATScanStats *stats = [LCATScanStats new];
    BOOL secondaryLC = [self isSecondaryLiveContainer];

    NSMutableArray<NSDictionary *> *roots = [NSMutableArray array];
    NSURL *docs = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].lastObject;
    if (!secondaryLC && docs) {
        [roots addObject:@{@"url": [docs URLByAppendingPathComponent:@"Applications"], @"shared": @NO}];
    }
    NSURL *groupURL = LCATSendId(NSClassFromString(@"LCSharedUtils"), @"appGroupPath");
    if (![groupURL isKindOfClass:NSURL.class]) {
        NSString *groupStr = LCATSafeString(LCATSendId(NSUserDefaults.class, @"lcAppGroupPath"));
        if (groupStr.length > 0) groupURL = [NSURL fileURLWithPath:groupStr];
    }
    if (!groupURL) {
        groupURL = [fm containerURLForSecurityApplicationGroupIdentifier:@"group.com.SideStore.SideStore"];
    }
    if (groupURL) {
        [roots addObject:@{@"url": [groupURL URLByAppendingPathComponent:@"LiveContainer/Applications"], @"shared": @YES}];
    }

    NSMutableArray<LCATAppEntry *> *entries = [NSMutableArray array];
    NSMutableSet<NSString *> *seenPaths = [NSMutableSet set];
    NSMutableSet<NSString *> *seenFolders = [NSMutableSet set];
    NSMutableSet<NSString *> *ambiguousFolders = [NSMutableSet set];

    for (NSDictionary *rootInfo in roots) {
        NSURL *root = rootInfo[@"url"];
        BOOL isShared = [rootInfo[@"shared"] boolValue];
        NSArray<NSURL *> *items = [fm contentsOfDirectoryAtURL:root
                                    includingPropertiesForKeys:nil
                                                       options:NSDirectoryEnumerationSkipsHiddenFiles
                                                         error:nil];
        for (NSURL *url in items) {
            if (![url.pathExtension.lowercaseString isEqualToString:@"app"]) continue;
            NSString *canonical = url.URLByResolvingSymlinksInPath.path ?: url.path;
            if ([seenPaths containsObject:canonical]) continue;
            [seenPaths addObject:canonical];

            NSString *folder = url.lastPathComponent;
            if ([seenFolders containsObject:folder]) {
                [ambiguousFolders addObject:folder];
            }
            [seenFolders addObject:folder];

            NSURL *infoURL = [url URLByAppendingPathComponent:@"Info.plist"];
            NSURL *metaURL = [url URLByAppendingPathComponent:@"LCAppInfo.plist"];
            NSDictionary *info = LCATReadPlist(infoURL);
            BOOL metaExists = [fm fileExistsAtPath:metaURL.path];
            NSDictionary *meta = metaExists ? LCATReadPlist(metaURL) : nil;
            if (!info || (metaExists && !meta)) {
                stats.damagedCount++;
                continue;
            }
            // Skip 32-bit emulator runtime helper entries
            if ([info[@"LC32BitTranslationLayer"] boolValue]) continue;

            BOOL hidden = [info[@"isHidden"] boolValue] || [meta[@"isHidden"] boolValue];
            if (hidden) {
                stats.hiddenCount++;
                if (!includeHidden) continue;
            }

            LCATAppEntry *entry = [LCATAppEntry new];
            entry.bundleURL = url;
            entry.folderName = folder;
            entry.storageKey = [NSString stringWithFormat:@"%@_%@", isShared ? @"shared" : @"private", LCATSanitizeFolderKey(folder)];
            entry.isShared = isShared;
            entry.isHidden = hidden;
            entry.isLocked = [meta[@"isLocked"] boolValue];
            entry.isJITNeeded = [meta[@"isJITNeeded"] boolValue] || [meta[@"is32bit"] boolValue];
            entry.is32Bit = [meta[@"is32bit"] boolValue];

            NSString *bid = [meta[@"doUseLCBundleId"] boolValue] ? LCATSafeString(meta[@"LCOrignalBundleIdentifier"]) : nil;
            if (bid.length == 0) bid = LCATSafeString(info[@"CFBundleIdentifier"]);
            entry.bundleId = bid ?: folder;

            NSString *disp = LCATSafeString(info[@"CFBundleDisplayName"]);
            if (disp.length == 0) disp = LCATSafeString(info[@"CFBundleName"]);
            if (disp.length == 0) disp = LCATSafeString(info[@"CFBundleExecutable"]);
            if (disp.length == 0) disp = folder.stringByDeletingPathExtension;
            entry.originalName = disp;

            entry.version = LCATSafeString(info[@"CFBundleShortVersionString"]) ?: LCATSafeString(info[@"CFBundleVersion"]);
            entry.dataUUID = LCATSafeString(meta[@"LCDataUUID"]);
            entry.tweakFolder = LCATSafeString(meta[@"LCTweakFolder"]);
            entry.remark = LCATSafeString(meta[@"remark"]);
            if ([meta[@"lastLaunched"] isKindOfClass:NSDate.class]) {
                entry.lastLaunched = meta[@"lastLaunched"];
            }
            if ([meta[@"LCContainers"] isKindOfClass:NSArray.class]) {
                entry.containers = meta[@"LCContainers"];
            } else {
                entry.containers = @[];
            }
            [entries addObject:entry];
        }
    }

    // Disambiguate private vs shared collisions cleanly (native livecontainer-launch resolves private-first)
    if (ambiguousFolders.count > 0) {
        NSUInteger before = entries.count;
        [entries filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(LCATAppEntry *e, NSDictionary *b) {
            if ([ambiguousFolders containsObject:e.folderName] && e.isShared) return NO;
            return YES;
        }]];
        stats.ambiguousCount = before - entries.count;
    }

    NSMutableDictionary<NSString *, NSNumber *> *rank = [NSMutableDictionary dictionary];
    for (id key in savedOrder) {
        if ([key isKindOfClass:NSString.class]) {
            rank[(NSString *)key] = @(rank.count);
        }
    }
    [entries sortUsingComparator:^NSComparisonResult(LCATAppEntry *a, LCATAppEntry *b) {
        if (a.isHidden != b.isHidden) return a.isHidden ? NSOrderedDescending : NSOrderedAscending;
        NSNumber *ra = rank[a.folderName] ?: rank[a.storageKey];
        NSNumber *rb = rank[b.folderName] ?: rank[b.storageKey];
        if (ra && rb) return [ra compare:rb];
        if (ra) return NSOrderedAscending;
        if (rb) return NSOrderedDescending;
        return [a.originalName localizedStandardCompare:b.originalName];
    }];

    stats.visibleCount = entries.count;
    if (statsOut) *statsOut = stats;
    return entries;
}

+ (nullable UIImage *)fastBundleIconForEntry:(LCATAppEntry *)entry {
    if (!entry.bundleURL) return nil;
    NSArray<NSString *> *candidates = @[
        @"LCAppIconLight.png", @"LCAppIconDark.png",
        @"AppIcon60x60@3x.png", @"AppIcon60x60@2x.png",
        @"AppIcon76x76@2x~ipad.png", @"Icon-60@3x.png", @"Icon-60@2x.png"
    ];
    for (NSString *name in candidates) {
        NSString *p = [entry.bundleURL URLByAppendingPathComponent:name].path;
        UIImage *img = [UIImage imageWithContentsOfFile:p];
        if (img) return img;
    }
    // Check CFBundleIcons primary icon files
    NSDictionary *info = LCATReadPlist([entry.bundleURL URLByAppendingPathComponent:@"Info.plist"]);
    NSArray *files = info[@"CFBundleIcons"][@"CFBundlePrimaryIcon"][@"CFBundleIconFiles"];
    if ([files isKindOfClass:NSArray.class]) {
        for (NSString *base in files.reverseObjectEnumerator) {
            if (![base isKindOfClass:NSString.class]) continue;
            for (NSString *suffix in @[@"@3x.png", @"@2x.png", @".png", @""]) {
                NSString *p = [entry.bundleURL URLByAppendingPathComponent:[base stringByAppendingString:suffix]].path;
                UIImage *img = [UIImage imageWithContentsOfFile:p];
                if (img) return img;
            }
        }
    }
    return nil;
}

+ (void)loadNativeIconForEntry:(LCATAppEntry *)entry
                      darkMode:(BOOL)darkMode
                    completion:(void (^)(UIImage * _Nullable image))completion {
    if (!entry || !completion) return;
    NSString *cacheKey = [NSString stringWithFormat:@"%@:%d", entry.bundleURL.path, darkMode ? 1 : 0];
    UIImage *cached = [LCATNativeIconCache objectForKey:cacheKey];
    if (cached) {
        completion(cached);
        return;
    }
    dispatch_async(LCATIconWorkQueue, ^{
        UIImage *img = nil;
        NSString *diskName = darkMode ? @"LCAppIconDark.png" : @"LCAppIconLight.png";
        NSString *diskPath = [entry.bundleURL URLByAppendingPathComponent:diskName].path;
        if ([NSFileManager.defaultManager fileExistsAtPath:diskPath]) {
            img = [UIImage imageWithContentsOfFile:diskPath];
        }
        if (!img) {
            SEL sel = NSSelectorFromString(@"generateIconForBundleURL:style:hasBorder:");
            if ([UIImage.class respondsToSelector:sel]) {
                @try {
                    NSInteger style = darkMode ? 1 : 0;
                    img = ((id (*)(id, SEL, id, NSInteger, BOOL))objc_msgSend)(UIImage.class, sel, entry.bundleURL, style, NO);
                } @catch (__unused NSException *ex) {
                    img = nil;
                }
            }
        }
        if (!img) img = [self fastBundleIconForEntry:entry];
        if (img) {
            NSUInteger cost = (NSUInteger)(img.size.width * img.size.height * img.scale * img.scale * 4.0);
            [LCATNativeIconCache setObject:img forKey:cacheKey cost:cost];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(img);
        });
    });
}

+ (void)purgeIconCache {
    [LCATNativeIconCache removeAllObjects];
}

+ (void)launchEntry:(LCATAppEntry *)entry
      containerUUID:(nullable NSString *)containerUUID
           forceJIT:(nullable NSNumber *)forceJIT
         completion:(nullable void (^)(BOOL accepted, NSString * _Nullable errorMessage))completion {
    if (!entry || entry.folderName.length == 0) {
        if (completion) completion(NO, @"无效的应用条目");
        return;
    }
    NSString *scheme = [self appUrlScheme];
    if (scheme.length == 0) {
        if (completion) completion(NO, @"LiveContainer 未暴露 URL Scheme，请切换至原版列表启动。");
        return;
    }

    // Notify all visual/audio engines to release memory & stop audio BEFORE launch!
    [NSNotificationCenter.defaultCenter postNotificationName:LCATPrepareForGameLaunchNotification object:entry];

    NSURLComponents *comp = [NSURLComponents new];
    comp.scheme = scheme;
    comp.host = @"livecontainer-launch";
    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray arrayWithObject:[NSURLQueryItem queryItemWithName:@"bundle-name" value:entry.folderName]];
    if (containerUUID.length > 0) {
        [items addObject:[NSURLQueryItem queryItemWithName:@"container-folder-name" value:containerUUID]];
    }
    if (forceJIT != nil) {
        [items addObject:[NSURLQueryItem queryItemWithName:@"jit" value:forceJIT.boolValue ? @"true" : @"false"]];
    }
    comp.queryItems = items;
    NSURL *launchURL = comp.URL;
    if (!launchURL) {
        if (completion) completion(NO, @"无法构造启动链接");
        return;
    }

    LCATLog(@"Launching via native URL scheme (jit=%@, customContainer=%@)", forceJIT ?: @"default", containerUUID.length ? @"yes" : @"no");
    [UIApplication.sharedApplication openURL:launchURL options:@{} completionHandler:^(BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(success, success ? nil : @"系统拒绝了启动请求，请切回原版列表尝试。");
            }
        });
    }];
}

+ (void)launchBuiltInSideStoreWithCompletion:(nullable void (^)(BOOL accepted, NSString * _Nullable errorMessage))completion {
    if (![self isBuiltInSideStoreAvailable]) {
        if (completion) completion(NO, @"当前 LiveContainer 未内置 SideStore");
        return;
    }
    [NSNotificationCenter.defaultCenter postNotificationName:LCATPrepareForGameLaunchNotification object:nil];
    NSString *scheme = [self appUrlScheme];
    if (scheme.length == 0) {
        if (completion) completion(NO, @"未找到 LiveContainer URL Scheme");
        return;
    }
    NSURLComponents *comp = [NSURLComponents new];
    comp.scheme = scheme;
    comp.host = @"livecontainer-launch";
    comp.queryItems = @[[NSURLQueryItem queryItemWithName:@"bundle-name" value:@"builtinSideStore"]];
    [UIApplication.sharedApplication openURL:comp.URL options:@{} completionHandler:^(BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(success, success ? nil : @"无法启动内置 SideStore");
        });
    }];
}

+ (BOOL)setEntry:(LCATAppEntry *)entry hidden:(BOOL)hidden error:(NSError **)error {
    if (!entry.bundleURL) return NO;
    NSURL *metaURL = [entry.bundleURL URLByAppendingPathComponent:@"LCAppInfo.plist"];
    NSMutableDictionary *meta = [[NSDictionary dictionaryWithContentsOfURL:metaURL] mutableCopy] ?: [NSMutableDictionary dictionary];
    meta[@"isHidden"] = @(hidden);
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:meta format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    if (!data) return NO;
    return [data writeToURL:metaURL options:NSDataWritingAtomic error:error];
}

+ (BOOL)setEntry:(LCATAppEntry *)entry tweakFolder:(nullable NSString *)tweakFolder error:(NSError **)error {
    if (!entry.bundleURL) return NO;
    NSURL *metaURL = [entry.bundleURL URLByAppendingPathComponent:@"LCAppInfo.plist"];
    NSMutableDictionary *meta = [[NSDictionary dictionaryWithContentsOfURL:metaURL] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (tweakFolder.length > 0) {
        meta[@"LCTweakFolder"] = tweakFolder;
    } else {
        [meta removeObjectForKey:@"LCTweakFolder"];
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:meta format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    if (!data) return NO;
    BOOL ok = [data writeToURL:metaURL options:NSDataWritingAtomic error:error];
    if (ok) entry.tweakFolder = tweakFolder.length > 0 ? tweakFolder : nil;
    return ok;
}

+ (BOOL)setEntry:(LCATAppEntry *)entry jitNeeded:(BOOL)jitNeeded error:(NSError **)error {
    if (!entry.bundleURL) return NO;
    NSURL *metaURL = [entry.bundleURL URLByAppendingPathComponent:@"LCAppInfo.plist"];
    NSMutableDictionary *meta = [[NSDictionary dictionaryWithContentsOfURL:metaURL] mutableCopy] ?: [NSMutableDictionary dictionary];
    meta[@"isJITNeeded"] = @(jitNeeded);
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:meta format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    if (!data) return NO;
    BOOL ok = [data writeToURL:metaURL options:NSDataWritingAtomic error:error];
    if (ok) entry.isJITNeeded = jitNeeded;
    return ok;
}

+ (NSArray<NSString *> *)availableTweakFolders {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableOrderedSet<NSString *> *folders = [NSMutableOrderedSet orderedSet];
    NSMutableArray<NSURL *> *tweakRoots = [NSMutableArray array];
    NSURL *docs = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].lastObject;
    if (docs) [tweakRoots addObject:[docs URLByAppendingPathComponent:@"Tweaks"]];
    NSURL *groupURL = LCATSendId(NSClassFromString(@"LCSharedUtils"), @"appGroupPath");
    if (![groupURL isKindOfClass:NSURL.class]) {
        NSString *groupStr = LCATSafeString(LCATSendId(NSUserDefaults.class, @"lcAppGroupPath"));
        if (groupStr.length > 0) groupURL = [NSURL fileURLWithPath:groupStr];
    }
    if (groupURL) [tweakRoots addObject:[groupURL URLByAppendingPathComponent:@"LiveContainer/Tweaks"]];

    for (NSURL *root in tweakRoots) {
        NSArray<NSURL *> *items = [fm contentsOfDirectoryAtURL:root
                                    includingPropertiesForKeys:@[NSURLIsDirectoryKey]
                                                       options:NSDirectoryEnumerationSkipsHiddenFiles
                                                         error:nil];
        for (NSURL *u in items) {
            NSNumber *isDir = nil;
            [u getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
            if (isDir.boolValue && u.lastPathComponent.length > 0) {
                [folders addObject:u.lastPathComponent];
            }
        }
    }
    return [folders.array sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

+ (BOOL)uninstallEntry:(LCATAppEntry *)entry deleteContainers:(BOOL)deleteContainers error:(NSError **)error {
    if (!entry.bundleURL || entry.isShared) return NO;
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![fm removeItemAtURL:entry.bundleURL error:error]) return NO;
    if (deleteContainers && entry.containers.count > 0) {
        NSURL *docs = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].lastObject;
        NSURL *dataRoot = [docs URLByAppendingPathComponent:@"Data/Application"];
        for (NSDictionary *c in entry.containers) {
            NSString *folder = [c isKindOfClass:NSDictionary.class] ? LCATSafeString(c[@"folderName"]) : nil;
            if (folder.length > 0 && LCATIsSafeRelativePath(folder)) {
                [fm removeItemAtURL:[dataRoot URLByAppendingPathComponent:folder] error:nil];
            }
        }
    }
    return YES;
}

+ (void)syncCustomSortOrderToLiveContainerIfEnabled:(NSArray<LCATAppEntry *> *)orderedEntries {
    NSUserDefaults *group = [self appGroupDefaults];
    if (!group) return;
    if (![[group stringForKey:@"LCAppSortType"] isEqualToString:@"custom"]) return;
    NSMutableArray<NSString *> *nativeOrder = [NSMutableArray arrayWithCapacity:orderedEntries.count];
    for (LCATAppEntry *e in orderedEntries) {
        if (e.bundleId.length > 0 && e.folderName.length > 0) {
            [nativeOrder addObject:[NSString stringWithFormat:@"%@:%@", e.bundleId, e.folderName]];
        }
    }
    [group setObject:nativeOrder forKey:@"LCCustomSortOrder"];
}

+ (nullable NSString *)resolvedContainerFolderForEntry:(LCATAppEntry *)entry explicitUUID:(nullable NSString *)containerUUID {
    if (containerUUID.length > 0 && LCATIsSafeRelativePath(containerUUID)) return containerUUID;
    if (entry.dataUUID.length > 0 && LCATIsSafeRelativePath(entry.dataUUID)) return entry.dataUUID;
    for (NSDictionary *c in entry.containers) {
        if (![c isKindOfClass:NSDictionary.class]) continue;
        NSString *folder = LCATSafeString(c[@"folderName"]);
        if (folder.length > 0 && LCATIsSafeRelativePath(folder)) return folder;
    }
    return nil;
}

+ (nullable NSURL *)dataFolderURLForEntry:(LCATAppEntry *)entry containerUUID:(nullable NSString *)containerUUID {
    if (!entry) return nil;
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *folder = [self resolvedContainerFolderForEntry:entry explicitUUID:containerUUID];
    if (entry.isShared) {
        NSURL *groupURL = LCATSendId(NSClassFromString(@"LCSharedUtils"), @"appGroupPath");
        if (![groupURL isKindOfClass:NSURL.class]) {
            NSString *groupStr = LCATSafeString(LCATSendId(NSUserDefaults.class, @"lcAppGroupPath"));
            if (groupStr.length > 0) groupURL = [NSURL fileURLWithPath:groupStr];
        }
        if (!groupURL) {
            groupURL = [fm containerURLForSecurityApplicationGroupIdentifier:@"group.com.SideStore.SideStore"];
        }
        if (!groupURL) return nil;
        NSURL *dataRoot = [groupURL URLByAppendingPathComponent:@"LiveContainer/Data/Application"];
        return folder.length ? [dataRoot URLByAppendingPathComponent:folder] : dataRoot;
    } else {
        NSURL *docs = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].lastObject;
        if (!docs) return nil;
        NSURL *dataRoot = [docs URLByAppendingPathComponent:@"Data/Application"];
        return folder.length ? [dataRoot URLByAppendingPathComponent:folder] : dataRoot;
    }
}

+ (void)openDataFolderForEntry:(LCATAppEntry *)entry
                 containerUUID:(nullable NSString *)containerUUID
                    completion:(nullable void (^)(BOOL opened, NSString * _Nullable message, NSString * _Nullable folderPath))completion {
    if (!entry) {
        if (completion) completion(NO, @"无效的应用条目", nil);
        return;
    }
    NSURL *folderURL = [self dataFolderURLForEntry:entry containerUUID:containerUUID];
    NSString *folderPath = folderURL.path;
    if (folderPath.length == 0) {
        if (completion) completion(NO, @"未找到该应用的数据容器目录，请先启动一次应用生成数据容器。", nil);
        return;
    }
    if (entry.isShared) {
        // Matches upstream LiveContainer behavior: Files app's shareddocuments:// only opens private Documents/.
        if (completion) completion(NO, @"该应用为共享应用，其数据位于 App Group 容器内，iOS「文件」无法直接通过快捷链接跳转。您可以复制路径或在原版列表将其转为私有应用。", folderPath);
        return;
    }
    if (![NSFileManager.defaultManager fileExistsAtPath:folderPath]) {
        [NSFileManager.defaultManager createDirectoryAtPath:folderPath withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSString *encodedPath = [folderPath stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet] ?: folderPath;
    NSURL *filesURL = [NSURL URLWithString:[@"shareddocuments://" stringByAppendingString:encodedPath]];
    if (!filesURL) {
        if (completion) completion(NO, @"无法构造「文件」App 跳转链接。", folderPath);
        return;
    }
    LCATLog(@"Opening app data folder in Files app");
    [UIApplication.sharedApplication openURL:filesURL options:@{} completionHandler:^(BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(success, success ? nil : @"未能拉起系统「文件」App，请确认已安装系统「文件」应用。", folderPath);
            }
        });
    }];
}

+ (void)openAppBundleFolderForEntry:(LCATAppEntry *)entry
                         completion:(nullable void (^)(BOOL opened, NSString * _Nullable message, NSString * _Nullable folderPath))completion {
    if (!entry || !entry.bundleURL.path.length) {
        if (completion) completion(NO, @"未找到应用包目录", nil);
        return;
    }
    NSString *path = entry.bundleURL.path;
    if (entry.isShared) {
        if (completion) completion(NO, @"该应用为共享应用，应用包位于 App Group 沙盒中，iOS「文件」不支持直接跳转。您可复制目录路径查看。", path);
        return;
    }
    NSString *encoded = [path stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet] ?: path;
    NSURL *filesURL = [NSURL URLWithString:[@"shareddocuments://" stringByAppendingString:encoded]];
    if (!filesURL) {
        if (completion) completion(NO, @"无法构造跳转链接", path);
        return;
    }
    [UIApplication.sharedApplication openURL:filesURL options:@{} completionHandler:^(BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(success, success ? nil : @"未能打开系统「文件」App。", path);
        });
    }];
}

+ (nullable NSString *)launchURLStringForEntry:(LCATAppEntry *)entry
                                 containerUUID:(nullable NSString *)containerUUID
                                      forceJIT:(nullable NSNumber *)forceJIT {
    if (!entry || entry.folderName.length == 0) return nil;
    NSString *scheme = [self appUrlScheme];
    if (scheme.length == 0) return nil;
    NSURLComponents *comp = [NSURLComponents new];
    comp.scheme = scheme;
    comp.host = @"livecontainer-launch";
    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray arrayWithObject:[NSURLQueryItem queryItemWithName:@"bundle-name" value:entry.folderName]];
    NSString *uuid = containerUUID.length ? containerUUID : entry.dataUUID;
    if (uuid.length > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"container-folder-name" value:uuid]];
    if (forceJIT != nil) [items addObject:[NSURLQueryItem queryItemWithName:@"jit" value:forceJIT.boolValue ? @"true" : @"false"]];
    comp.queryItems = items;
    return comp.URL.absoluteString;
}

+ (nullable NSDate *)provisioningExpirationDate {
    static NSDate *cachedDate = nil;
    static BOOL didRead = NO;
    if (didRead) return cachedDate;
    didRead = YES;

    NSString *profilePath = [NSBundle.mainBundle pathForResource:@"embedded" ofType:@"mobileprovision"];
    if (profilePath.length == 0) return nil;
    NSData *raw = [NSData dataWithContentsOfFile:profilePath];
    if (raw.length < 32) return nil;

    NSData *startTag = [@"<plist" dataUsingEncoding:NSASCIIStringEncoding];
    NSData *endTag = [@"</plist>" dataUsingEncoding:NSASCIIStringEncoding];
    NSRange startRange = [raw rangeOfData:startTag options:0 range:NSMakeRange(0, raw.length)];
    if (startRange.location == NSNotFound) return nil;
    NSRange endRange = [raw rangeOfData:endTag options:0 range:NSMakeRange(startRange.location, raw.length - startRange.location)];
    if (endRange.location == NSNotFound) return nil;

    NSData *plistData = [raw subdataWithRange:NSMakeRange(startRange.location, NSMaxRange(endRange) - startRange.location)];
    NSDictionary *dict = [NSPropertyListSerialization propertyListWithData:plistData options:0 format:NULL error:nil];
    if ([dict isKindOfClass:NSDictionary.class] && [dict[@"ExpirationDate"] isKindOfClass:NSDate.class]) {
        cachedDate = dict[@"ExpirationDate"];
    }
    return cachedDate;
}

+ (NSString *)compactStatusSummaryString {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];

    // Free storage
    NSURL *home = [NSURL fileURLWithPath:NSHomeDirectory()];
    NSNumber *avail = nil;
    if ([home getResourceValue:&avail forKey:NSURLVolumeAvailableCapacityForImportantUsageKey error:nil] && avail) {
        double gb = avail.doubleValue / (1000.0 * 1000.0 * 1000.0);
        [parts addObject:[NSString stringWithFormat:@"余 %.1fGB", gb]];
    }

    // Provisioning / signing certificate expiry countdown
    NSDate *exp = [self provisioningExpirationDate];
    if (exp) {
        NSTimeInterval left = [exp timeIntervalSinceNow];
        if (left <= 0) {
            [parts addObject:@"签名已过期"];
        } else if (left < 86400.0) {
            NSInteger hrs = MAX(1, (NSInteger)floor(left / 3600.0));
            [parts addObject:[NSString stringWithFormat:@"证书剩 %ldh", (long)hrs]];
        } else {
            NSInteger days = (NSInteger)ceil(left / 86400.0);
            [parts addObject:[NSString stringWithFormat:@"证书剩 %ld天", (long)days]];
        }
    }

    if (parts.count == 0) {
        return [NSString stringWithFormat:@"LC %@", [self detectedLiveContainerVersion]];
    }
    return [parts componentsJoinedByString:@" · "];
}

static BOOL LCATViewHasMultitaskGuest(UIView *view, NSUInteger depth) {
    if (!view || view.hidden || view.alpha < 0.01 || depth > 8) return NO;
    NSString *clsName = NSStringFromClass(view.class);
    if ([clsName containsString:@"VirtualWindowsHost"] ||
        [clsName containsString:@"DecoratedAppScene"] ||
        [clsName containsString:@"AppSceneView"]) {
        if (view.subviews.count > 0 && !CGRectIsEmpty(view.bounds)) {
            return YES;
        }
    }
    for (UIView *sub in view.subviews) {
        if (LCATViewHasMultitaskGuest(sub, depth + 1)) return YES;
    }
    return NO;
}

+ (BOOL)isMultitaskGuestVisibleInWindow:(nullable UIWindow *)window {
    if (!window) return NO;
    return LCATViewHasMultitaskGuest(window.rootViewController.view, 0);
}

+ (void)checkForLatestReleaseWithCompletion:(void (^)(NSString * _Nullable, NSString * _Nullable, NSString * _Nullable, NSError * _Nullable))completion {
    if (!completion) return;
    NSString *urlStr = [NSString stringWithFormat:@"https://api.github.com/repos/%@/releases/latest", LCATGitHubRepo];
    NSURL *url = [NSURL URLWithString:urlStr];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10.0];
    [req setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    [req setValue:@"LCAnimeTheme" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (err || !data) {
                completion(nil, nil, nil, err);
                return;
            }
            NSHTTPURLResponse *http = (NSHTTPURLResponse *)resp;
            if (http.statusCode != 200) {
                NSError *httpErr = [NSError errorWithDomain:@"LCATUpdate" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"GitHub API 返回状态 %ld", (long)http.statusCode]}];
                completion(nil, nil, nil, httpErr);
                return;
            }
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if (![json isKindOfClass:NSDictionary.class]) {
                completion(nil, nil, nil, nil);
                return;
            }
            NSString *tag = LCATSafeString(json[@"tag_name"]);
            NSString *htmlURL = LCATSafeString(json[@"html_url"]);
            NSString *body = LCATSafeString(json[@"body"]);
            completion(tag, htmlURL, body, nil);
        });
    }] resume];
}

@end
