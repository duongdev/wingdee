// CGVirtualDisplay is in CoreGraphics but has no public header. These are the parts the helper uses.
#import <Cocoa/Cocoa.h>

@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)refreshRate;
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
@property (retain) NSArray<CGVirtualDisplayMode *> *modes;
@end

@interface CGVirtualDisplay : NSObject
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@property (readonly) CGDirectDisplayID displayID;
@end
