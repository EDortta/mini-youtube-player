// Gera os PNGs do ícone. uso: icon pasta.iconset | icon -web pasta (fundo inteiro: o Android recorta a forma)
#import <Cocoa/Cocoa.h>
static void Draw(int px, BOOL full, NSString *file) {
    NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:px pixelsHigh:px bitsPerSample:8
        samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:r]];
    NSAffineTransform *t = [NSAffineTransform transform]; [t scaleBy:px / 100.0]; [t concat];
    NSBezierPath *box = full ? [NSBezierPath bezierPathWithRect:NSMakeRect(0, 0, 100, 100)]
                             : [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(6, 14, 88, 72) xRadius:14 yRadius:14];
    NSGradient *g = [[NSGradient alloc] initWithStartingColor:[NSColor colorWithCalibratedRed:.10 green:.62 blue:.60 alpha:1]
                                                 endingColor:[NSColor colorWithCalibratedRed:.05 green:.27 blue:.42 alpha:1]];
    [g drawInBezierPath:box angle:-90];
    [NSColor.whiteColor set];
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(38, 36)]; [p lineToPoint:NSMakePoint(38, 74)]; [p lineToPoint:NSMakePoint(69, 55)];
    [p closePath]; p.lineJoinStyle = NSRoundLineJoinStyle; p.lineWidth = 4; [p fill]; [p stroke];
    [[NSColor colorWithCalibratedWhite:1 alpha:.45] set];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(18, 22, 64, 4) xRadius:2 yRadius:2] fill];
    [NSColor.whiteColor set];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(18, 22, 26, 4) xRadius:2 yRadius:2] fill];
    [[r representationUsingType:NSPNGFileType properties:@{}] writeToFile:file atomically:YES];
}

int main(int argc, char **argv) { @autoreleasepool {
    if (argc == 3 && !strcmp(argv[1], "-web")) {
        for (int px = 192; px <= 512; px += 320) Draw(px, YES, [NSString stringWithFormat:@"%s/icon-%d.png", argv[2], px]);
        return 0;
    }
    if (argc < 2) return 1;
    for (int base = 16; base <= 512; base *= 2) for (int scale = 1; scale <= 2; scale++)
        Draw(base * scale, NO, [NSString stringWithFormat:@"%s/icon_%dx%d%s.png", argv[1], base, base, scale == 2 ? "@2x" : ""]);
} return 0; }
