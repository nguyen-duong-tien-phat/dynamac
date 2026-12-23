// Reads what is playing on the Mac through the private MediaRemote framework.
//
// Since macOS 15.4 MediaRemote only answers Apple-signed processes, so the app loads this library into
// /usr/bin/perl and talks to it over pipes: JSON lines out, one command per line in.
// It stops when stdin closes, which also happens when the app crashes.

#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <dlfcn.h>

typedef void (*GetInfo)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetFlag)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetObject)(dispatch_queue_t, void (^)(id));
typedef void (*GetCommands)(id, dispatch_queue_t, void (^)(NSArray *));

// Selectors of the private MRNowPlayingClient.
@interface NSObject (NowPlayingClient)
- (NSString *)bundleIdentifier;
- (NSString *)parentApplicationBundleIdentifier;
@end

enum { CommandPlay = 0, CommandPause = 1, CommandNext = 4, CommandPrevious = 5 };

static void *framework;
static NSData *lastArtwork;
static NSData *lastLine;
static NSUInteger generation;

static void writeLine(NSDictionary *message) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:message options:NSJSONWritingSortedKeys error:nil];
    if (!json || [json isEqual:lastLine]) return;
    lastLine = json;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static NSString *text(id value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    return [value length] > 300 ? [value substringWithRange:[value rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 300)]] : value;
}

static double number(id value) {
    double result = [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0;
    return isfinite(result) ? result : 0;
}

/// A small PNG, so that a page with a huge image cannot flood the pipe.
static NSString *thumbnail(NSData *data) {
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!source) return @"";
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)@{
        (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (id)kCGImageSourceThumbnailMaxPixelSize: @144,
    });
    CFRelease(source);
    if (!image) return @"";
    NSMutableData *png = [NSMutableData data];
    CGImageDestinationRef destination =
        CGImageDestinationCreateWithData((__bridge CFMutableDataRef)png, CFSTR("public.png"), 1, NULL);
    CGImageDestinationAddImage(destination, image, NULL);
    CGImageDestinationFinalize(destination);
    CFRelease(destination);
    CGImageRelease(image);
    return [png base64EncodedStringWithOptions:0];
}

static void send(NSDictionary *info, BOOL playing, id client, NSArray *commands) {
    if (!client || !info.count) {
        lastArtwork = nil;
        writeLine(@{});
        return;
    }
    NSDate *timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    NSString *parent = [client respondsToSelector:@selector(parentApplicationBundleIdentifier)]
        ? text([client parentApplicationBundleIdentifier]) : @"";
    NSMutableDictionary *message = [@{
        @"app": parent.length ? parent : text([client bundleIdentifier]),
        @"title": text(info[@"kMRMediaRemoteNowPlayingInfoTitle"]),
        @"artist": text(info[@"kMRMediaRemoteNowPlayingInfoArtist"]),
        @"duration": @(number(info[@"kMRMediaRemoteNowPlayingInfoDuration"])),
        @"elapsed": @(number(info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"])),
        @"rate": @(number(info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"])),
        @"playing": @(playing),
    } mutableCopy];
    if (commands) message[@"commands"] = commands;
    if ([timestamp isKindOfClass:NSDate.class]) message[@"timestamp"] = @(timestamp.timeIntervalSince1970);

    writeLine(message);
    NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
    if (![artwork isKindOfClass:NSData.class]) artwork = nil;
    if (artwork != lastArtwork && ![artwork isEqual:lastArtwork]) {
        lastArtwork = artwork;
        writeLine(@{@"artwork": artwork ? thumbnail(artwork) : @""});
    }
}

static void refresh(void) {
    GetInfo getInfo = dlsym(framework, "MRMediaRemoteGetNowPlayingInfo");
    GetFlag getPlaying = dlsym(framework, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    GetObject getClient = dlsym(framework, "MRMediaRemoteGetNowPlayingClient");
    GetCommands getCommands = dlsym(framework, "MRMediaRemoteGetSupportedCommandsForOrigin");
    int (*commandID)(id) = dlsym(framework, "MRMediaRemoteCommandInfoGetCommand");
    Boolean (*commandEnabled)(id) = dlsym(framework, "MRMediaRemoteCommandInfoGetEnabled");
    dispatch_queue_t queue = dispatch_get_main_queue();
    NSUInteger current = ++generation;

    getClient(queue, ^(id client) {
        getPlaying(queue, ^(Boolean playing) {
            getInfo(queue, ^(NSDictionary *info) {
                void (^finish)(NSArray *) = ^(NSArray *supported) {
                    if (current != generation) return;
                    NSMutableArray *commands = supported ? [NSMutableArray array] : nil;
                    for (id command in supported) {
                        if (commandEnabled(command)) [commands addObject:@(commandID(command))];
                    }
                    send(info, playing, client, commands);
                };
                if (getCommands && commandID && commandEnabled) getCommands(nil, queue, finish);
                else finish(nil);
            });
        });
    });
}

static void perform(NSString *line) {
    Boolean (*sendCommand)(int, NSDictionary *) = dlsym(framework, "MRMediaRemoteSendCommand");
    void (*setElapsed)(double) = dlsym(framework, "MRMediaRemoteSetElapsedTime");
    if ([line isEqual:@"play"] && sendCommand) sendCommand(CommandPlay, nil);
    else if ([line isEqual:@"pause"] && sendCommand) sendCommand(CommandPause, nil);
    else if ([line isEqual:@"next"] && sendCommand) sendCommand(CommandNext, nil);
    else if ([line isEqual:@"previous"] && sendCommand) sendCommand(CommandPrevious, nil);
    else if ([line hasPrefix:@"seek "] && setElapsed) setElapsed([line substringFromIndex:5].doubleValue);
}

/// Called by perl as an XSUB. Never returns.
__attribute__((visibility("default"))) void dynamac_run(void) {
    framework = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    void (*registerForNotifications)(dispatch_queue_t) =
        framework ? dlsym(framework, "MRMediaRemoteRegisterForNowPlayingNotifications") : NULL;
    if (!registerForNotifications || !dlsym(framework, "MRMediaRemoteGetNowPlayingInfo")
        || !dlsym(framework, "MRMediaRemoteGetNowPlayingApplicationIsPlaying")
        || !dlsym(framework, "MRMediaRemoteGetNowPlayingClient")) {
        fprintf(stderr, "MediaRemote has changed on this version of macOS\n");
        exit(2);
    }

    dispatch_queue_t queue = dispatch_get_main_queue();
    // Several notifications arrive for one change, so they are merged into one read.
    dispatch_source_t merged = dispatch_source_create(DISPATCH_SOURCE_TYPE_DATA_ADD, 0, 0, queue);
    dispatch_source_set_event_handler(merged, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), queue, ^{ refresh(); });
    });
    dispatch_resume(merged);
    for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                             @"kMRMediaRemoteSupportedCommandsDidChangeNotification"]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil
                                                    usingBlock:^(NSNotification *note) {
            dispatch_source_merge_data(merged, 1);
        }];
    }
    registerForNotifications(queue);
    refresh();

    [NSThread detachNewThreadWithBlock:^{
        char *line = NULL;
        size_t capacity = 0;
        while (getline(&line, &capacity, stdin) > 0) {
            NSString *command = [@(line) ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
            dispatch_async(queue, ^{ perform(command); });
        }
        exit(0);
    }];
    CFRunLoopRun();
}
