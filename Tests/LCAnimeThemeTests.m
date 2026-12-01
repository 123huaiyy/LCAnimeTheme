#import <Foundation/Foundation.h>
#import "../Sources/LCATCommon.h"
#import "../Sources/LCATZipArchive.h"
#import <zlib.h>

static void AssertTrue(BOOL cond, NSString *name) {
    if (!cond) {
        fprintf(stderr, "FAIL: %s\n", name.UTF8String);
        exit(1);
    }
    printf("PASS: %s\n", name.UTF8String);
}

static NSData *BuildMaliciousZipSingleEntry(NSString *entryName, NSData *payload) {
    NSMutableData *arc = [NSMutableData data];
    NSMutableData *cd = [NSMutableData data];
    NSData *nameData = [entryName dataUsingEncoding:NSUTF8StringEncoding];
    uint32_t crc = (uint32_t)crc32(0L, Z_NULL, 0);
    if (payload.length) crc = (uint32_t)crc32(crc, payload.bytes, (uInt)payload.length);

    uint16_t u16; uint32_t u32;
    #define W16(buf, v) do { u16 = (uint16_t)(v); [buf appendBytes:&u16 length:2]; } while(0)
    #define W32(buf, v) do { u32 = (uint32_t)(v); [buf appendBytes:&u32 length:4]; } while(0)

    W32(arc, 0x04034B50); W16(arc, 20); W16(arc, 0x0800); W16(arc, 0);
    W16(arc, 0); W16(arc, 0); W32(arc, crc); W32(arc, (uint32_t)payload.length); W32(arc, (uint32_t)payload.length);
    W16(arc, (uint16_t)nameData.length); W16(arc, 0);
    [arc appendData:nameData];
    [arc appendData:payload];

    uint32_t cdOff = (uint32_t)arc.length;
    W32(cd, 0x02014B50); W16(cd, 20); W16(cd, 20); W16(cd, 0x0800); W16(cd, 0);
    W16(cd, 0); W16(cd, 0); W32(cd, crc); W32(cd, (uint32_t)payload.length); W32(cd, (uint32_t)payload.length);
    W16(cd, (uint16_t)nameData.length); W16(cd, 0); W16(cd, 0); W16(cd, 0); W16(cd, 0); W32(cd, 0); W32(cd, 0);
    [cd appendData:nameData];

    [arc appendData:cd];
    W32(arc, 0x06054B50); W16(arc, 0); W16(arc, 0); W16(arc, 1); W16(arc, 1);
    W32(arc, (uint32_t)cd.length); W32(arc, cdOff); W16(arc, 0);
    return arc;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        // Optional CLI mode: validate an external .lctheme file
        if (argc > 1) {
            NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
            NSError *err = nil;
            NSDictionary *entries = [LCATZipArchive readEntriesFromZipAtURL:url limits:[LCATZipLimits defaultThemePackLimits] error:&err];
            AssertTrue(entries != nil && err == nil, [NSString stringWithFormat:@"External .lctheme valid (%@)", url.lastPathComponent]);
            AssertTrue(entries[@"manifest.json"] != nil, @"External .lctheme contains manifest.json");
            return 0;
        }

        // 1. Path & Extension Security
        AssertTrue(LCATIsSafeRelativePath(@"manifest.json"), @"Safe relative file");
        AssertTrue(LCATIsSafeRelativePath(@"decor/rana_paw.png"), @"Safe nested file");
        AssertTrue(!LCATIsSafeRelativePath(@"../escape.json"), @"Reject parent traversal");
        AssertTrue(!LCATIsSafeRelativePath(@"/etc/passwd"), @"Reject absolute path");
        AssertTrue(!LCATIsSafeRelativePath(@"dir\\evil.png"), @"Reject backslash path");
        AssertTrue(LCATIsAllowedThemePackExtension(@"png"), @"Allow png");
        AssertTrue(LCATIsAllowedThemePackExtension(@"mp4"), @"Allow mp4");
        AssertTrue(LCATIsAllowedThemePackExtension(@"ttf"), @"Allow ttf");
        AssertTrue(!LCATIsAllowedThemePackExtension(@"dylib"), @"Reject dylib executable");
        AssertTrue(!LCATIsAllowedThemePackExtension(@"sh"), @"Reject shell script");
        AssertTrue(!LCATIsAllowedThemePackExtension(@"js"), @"Reject script js");

        // 2. Color & Contrast Math
        double r = 0, g = 0, b = 0, a = 0;
        AssertTrue(LCATParseHexRGB(@"#77DD77", &r, &g, &b, &a), @"Parse Kaname Rāna #77DD77");
        AssertTrue([[LCATFormatHexRGB(r, g, b) uppercaseString] isEqualToString:@"#77DD77"], @"Format hex roundtrip");
        double lumDark = LCATRelativeLuminance(0.08, 0.14, 0.13);
        double lumLight = LCATRelativeLuminance(0.95, 1.0, 0.96);
        AssertTrue(LCATContrastRatio(lumDark, lumLight) > 10.0, @"High contrast luminance math");

        // 3. Semantic version compare
        AssertTrue(LCATCompareVersions(@"3.8.11", @"3.8.2") == NSOrderedDescending, @"3.8.11 > 3.8.2");
        AssertTrue(LCATCompareVersions(@"v1.0.0", @"1.0.0") == NSOrderedSame, @"v1.0.0 == 1.0.0");

        // 4. ZIP roundtrip (deflate + store + CRC32)
        NSURL *tmpZip = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"lcat_test.lctheme"]];
        NSData *jsonData = [@"{\"name\":\"Rana\",\"formatVersion\":1,\"pad\":\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"}" dataUsingEncoding:NSUTF8StringEncoding];
        const uint8_t fakePngBytes[] = {0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 'F', 'A', 'K', 'E', 'P', 'N', 'G', '1', '2', '3', '4'};
        NSData *fakePng = [NSData dataWithBytes:fakePngBytes length:sizeof(fakePngBytes)];
        NSError *err = nil;
        BOOL wrote = [LCATZipArchive createZipAtURL:tmpZip fromEntries:@{@"manifest.json": jsonData, @"decor/icon.png": fakePng} error:&err];
        AssertTrue(wrote && !err, @"ZIP archive creation");

        NSDictionary *readBack = [LCATZipArchive readEntriesFromZipAtURL:tmpZip limits:[LCATZipLimits defaultThemePackLimits] error:&err];
        AssertTrue(readBack.count == 2 && [readBack[@"manifest.json"] isEqualToData:jsonData] && [readBack[@"decor/icon.png"] isEqualToData:fakePng], @"ZIP roundtrip integrity & CRC");

        // 5. Reject path traversal ZIP
        NSURL *evilPathZip = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"lcat_evil_path.lctheme"]];
        [BuildMaliciousZipSingleEntry(@"../evil.json", jsonData) writeToURL:evilPathZip atomically:YES];
        err = nil;
        AssertTrue([LCATZipArchive readEntriesFromZipAtURL:evilPathZip limits:[LCATZipLimits defaultThemePackLimits] error:&err] == nil && err.code == LCATZipErrorUnsafePath, @"Reject path traversal inside ZIP");

        // 6. Reject executable dylib inside ZIP
        NSURL *evilExtZip = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"lcat_evil_ext.lctheme"]];
        [BuildMaliciousZipSingleEntry(@"payload.dylib", fakePng) writeToURL:evilExtZip atomically:YES];
        err = nil;
        AssertTrue([LCATZipArchive readEntriesFromZipAtURL:evilExtZip limits:[LCATZipLimits defaultThemePackLimits] error:&err] == nil && err.code == LCATZipErrorDisallowedExtension, @"Reject disallowed .dylib extension inside ZIP");

        // 7. Reject oversized payload (ZIP bomb budget)
        LCATZipLimits *tight = [LCATZipLimits defaultThemePackLimits];
        tight.maxTotalUncompressedBytes = 32;
        err = nil;
        AssertTrue([LCATZipArchive readEntriesFromZipAtURL:tmpZip limits:tight error:&err] == nil && err.code == LCATZipErrorSizeLimitExceeded, @"Reject ZIP exceeding size budget");

        printf("ALL HOST TESTS PASSED!\n");
    }
    return 0;
}
