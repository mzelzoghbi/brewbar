// Adds a second, virtual display for the screen test. Uses a private system class, so it is never part of the app.
// Usage: second-display <width> <height> <1 or 2 for Retina>. Stays until killed.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(uint32_t)width height:(uint32_t)height refreshRate:(double)rate;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(strong) NSArray *modes;
@property uint32_t hiDPI;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property(strong) NSString *name;
@property uint32_t maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@property(strong) dispatch_queue_t queue;
@end
@interface CGVirtualDisplay : NSObject
@property(readonly) CGDirectDisplayID displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        uint32_t width = atoi(argv[1]), height = atoi(argv[2]), scale = atoi(argv[3]);
        CGVirtualDisplayDescriptor *descriptor = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
        descriptor.name = @"Second";
        descriptor.maxPixelsWide = width * scale;
        descriptor.maxPixelsHigh = height * scale;
        descriptor.sizeInMillimeters = CGSizeMake(520, 320);
        descriptor.productID = 0x1234;
        descriptor.vendorID = 0x3456;
        descriptor.serialNum = 1;
        descriptor.queue = dispatch_get_main_queue();
        CGVirtualDisplay *display = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
        CGVirtualDisplaySettings *settings = [NSClassFromString(@"CGVirtualDisplaySettings") new];
        settings.hiDPI = scale > 1;
        settings.modes = @[[[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:width * scale height:height * scale refreshRate:60],
                           [[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:width height:height refreshRate:60]];
        printf("display %u %d\n", display.displayID, [display applySettings:settings]);
        sleep(1);
        // macOS starts without Retina. Ask for the mode with more pixels than points.
        NSArray *modes = CFBridgingRelease(CGDisplayCopyAllDisplayModes(display.displayID, (CFDictionaryRef)@{(id)kCGDisplayShowDuplicateLowResolutionModes: @YES}));
        for (id item in modes) {
            CGDisplayModeRef mode = (__bridge CGDisplayModeRef)item;
            if (CGDisplayModeGetWidth(mode) == width && CGDisplayModeGetPixelWidth(mode) == width * scale) {
                printf("mode %d\n", CGDisplaySetDisplayMode(display.displayID, mode, NULL));
                break;
            }
        }
        fflush(stdout);
        dispatch_main();
    }
}
