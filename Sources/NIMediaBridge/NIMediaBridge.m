#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include "NIMediaBridge.h"

typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*RegisterFn)(dispatch_queue_t);
typedef void (*IsPlayingFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*PIDFn)(dispatch_queue_t, void (^)(int));
typedef Boolean (*SendFn)(int, CFDictionaryRef);
typedef void (*SetElapsedFn)(double);

static GetInfoFn mrGetInfo;
static RegisterFn mrRegister;
static IsPlayingFn mrIsPlaying;
static PIDFn mrPID;
static SendFn mrSend;
static SetElapsedFn mrSetElapsed;

static NSString *const kPrefix = @"kMRMediaRemoteNowPlayingInfo";
static NSData *lastArtwork;
static unsigned long generation;

static void fail(const char *msg) {
    fprintf(stderr, "NIMediaBridge: %s\n", msg);
    exit(1);
}

static void load(void) {
    void *mr = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (!mr) fail("cannot load MediaRemote");
    mrGetInfo = (GetInfoFn)dlsym(mr, "MRMediaRemoteGetNowPlayingInfo");
    mrRegister = (RegisterFn)dlsym(mr, "MRMediaRemoteRegisterForNowPlayingNotifications");
    mrIsPlaying = (IsPlayingFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    mrPID = (PIDFn)dlsym(mr, "MRMediaRemoteGetNowPlayingApplicationPID");
    mrSend = (SendFn)dlsym(mr, "MRMediaRemoteSendCommand");
    mrSetElapsed = (SetElapsedFn)dlsym(mr, "MRMediaRemoteSetElapsedTime");
    if (!mrGetInfo || !mrRegister || !mrIsPlaying || !mrPID || !mrSend) fail("missing MediaRemote symbols");
}

static void emit(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static id jsonValue(id value) {
    if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]]) return value;
    if ([value isKindOfClass:[NSDate class]]) return @([(NSDate *)value timeIntervalSince1970]);
    return nil;
}

static void snapshot(void) {
    dispatch_queue_t q = dispatch_get_main_queue();
    mrGetInfo(q, ^(CFDictionaryRef cfInfo) {
        NSDictionary *info = (__bridge NSDictionary *)cfInfo;
        mrIsPlaying(q, ^(Boolean playing) {
            mrPID(q, ^(int pid) {
                NSMutableDictionary *fields = [NSMutableDictionary dictionary];
                for (id key in info) {
                    if (![key isKindOfClass:[NSString class]] || ![key hasPrefix:kPrefix]) continue;
                    NSString *name = [key substringFromIndex:kPrefix.length];
                    if ([name isEqualToString:@"ArtworkData"]) continue;
                    id value = jsonValue(info[key]);
                    if (value) fields[name] = value;
                }
                NSMutableDictionary *out = [@{
                    @"playing": @(playing),
                    @"pid": @(pid),
                    @"info": fields,
                } mutableCopy];
                NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                if (![art isKindOfClass:[NSData class]] || art.length == 0) {
                    out[@"artwork"] = @"none";
                    lastArtwork = nil;
                } else if (lastArtwork && [art isEqualToData:lastArtwork]) {
                    out[@"artwork"] = @"same";
                } else {
                    out[@"artwork"] = @"new";
                    out[@"artworkData"] = [art base64EncodedStringWithOptions:0];
                    lastArtwork = art;
                }
                emit(out);
            });
        });
    });
}

static void scheduleSnapshot(void) {
    unsigned long mine = ++generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (mine == generation) snapshot();
    });
}

void ni_stream(void *perl, void *cv) {
    (void)perl; (void)cv;
    load();
    mrRegister(dispatch_get_main_queue());
    NSArray *names = @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationClientStateDidChange",
    ];
    for (NSString *name in names) {
        [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:nil
                                                      usingBlock:^(NSNotification *n) { scheduleSnapshot(); }];
    }
    // Exit when the app that started us goes away (stdin closes).
    dispatch_source_t stdinSource = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, STDIN_FILENO, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(stdinSource, ^{
        char buf[256];
        if (read(STDIN_FILENO, buf, sizeof buf) <= 0) exit(0);
    });
    dispatch_resume(stdinSource);
    snapshot();
    CFRunLoopRun();
}

void ni_send(void *perl, void *cv) {
    (void)perl; (void)cv;
    load();
    const char *cmd = getenv("NI_CMD");
    if (!cmd) fail("NI_CMD not set");
    if (strcmp(cmd, "seek") == 0) {
        const char *arg = getenv("NI_ARG");
        if (mrSetElapsed && arg) mrSetElapsed(atof(arg));
    } else {
        mrSend(atoi(cmd), NULL);
    }
    // Give MediaRemote a moment to deliver the command before the process exits.
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.3, false);
    exit(0);
}
