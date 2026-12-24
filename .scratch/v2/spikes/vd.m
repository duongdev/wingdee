#import <Cocoa/Cocoa.h>
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)w height:(NSUInteger)h refreshRate:(double)r;
@end
@interface CGVirtualDisplayDescriptor : NSObject
@property (retain) dispatch_queue_t queue;
@property (copy) NSString *name;
@property uint32_t maxPixelsWide, maxPixelsHigh;
@property CGSize sizeInMillimeters;
@property uint32_t productID, vendorID, serialNum;
@end
@interface CGVirtualDisplaySettings : NSObject
@property uint32_t hiDPI;
@property (retain) NSArray *modes;
@end
@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@property (readonly) CGDirectDisplayID displayID;
@end
int main(int argc, char **argv) {
    @autoreleasepool {
        int w = atoi(argv[1]), h = atoi(argv[2]);
        CGVirtualDisplayDescriptor *d = [CGVirtualDisplayDescriptor new];
        d.queue = dispatch_get_main_queue(); d.name = @"Wingdee test";
        d.maxPixelsWide = w * 2; d.maxPixelsHigh = h * 2;
        d.sizeInMillimeters = CGSizeMake(w * 0.12, h * 0.12);
        d.productID = 0x1234; d.vendorID = 0x3456; d.serialNum = 1;
        CGVirtualDisplay *v = [[CGVirtualDisplay alloc] initWithDescriptor:d];
        CGVirtualDisplaySettings *s = [CGVirtualDisplaySettings new];
        s.hiDPI = 1;
        s.modes = @[[[CGVirtualDisplayMode alloc] initWithWidth:w height:h refreshRate:60]];
        BOOL ok = [v applySettings:s];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2.5]];
        CGDirectDisplayID id = v.displayID;
        CGDisplayModeRef m = CGDisplayCopyDisplayMode(id);
        CGRect b = CGDisplayBounds(id);
        printf("applied %d id %u points %.0fx%.0f pixels %zux%zu main %d online %d\n", ok, id, b.size.width, b.size.height,
               m ? CGDisplayModeGetPixelWidth(m) : 0, m ? CGDisplayModeGetPixelHeight(m) : 0, CGDisplayIsMain(id), CGDisplayIsOnline(id));
        uint32_t n = 0; CGGetOnlineDisplayList(0, NULL, &n); printf("displays online %u\n", n);
    }
    return 0;
}
