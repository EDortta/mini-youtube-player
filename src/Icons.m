#import "Icons.h"

static void Tri(CGFloat x, CGFloat tip) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p moveToPoint:NSMakePoint(x, 3)]; [p lineToPoint:NSMakePoint(x, 13)]; [p lineToPoint:NSMakePoint(tip, 8)];
    [p closePath]; [p fill];
}
static NSBezierPath *Stroke(CGFloat w) {
    NSBezierPath *p = [NSBezierPath bezierPath];
    p.lineWidth = w; p.lineCapStyle = NSRoundLineCapStyle; p.lineJoinStyle = NSRoundLineJoinStyle;
    return p;
}

NSImage *IconImage(Icon icon) {
    NSImage *img = [NSImage imageWithSize:NSMakeSize(16, 16) flipped:NO drawingHandler:^BOOL(NSRect r) {
        [NSColor.blackColor set];
        NSBezierPath *p;
        switch (icon) {
            case IconPlay: {
                p = [NSBezierPath bezierPath];
                [p moveToPoint:NSMakePoint(3.5, 2)]; [p lineToPoint:NSMakePoint(3.5, 14)]; [p lineToPoint:NSMakePoint(14, 8)];
                [p closePath]; [p fill]; break;
            }
            case IconPause: NSRectFill(NSMakeRect(3.5, 2.5, 3, 11)); NSRectFill(NSMakeRect(9.5, 2.5, 3, 11)); break;
            case IconBack: Tri(8, 1); Tri(15, 8); break;
            case IconForward: Tri(1, 8); Tri(8, 15); break;
            case IconNext: Tri(2, 11); NSRectFill(NSMakeRect(11.5, 3, 2.5, 10)); break;
            case IconPhone:
                p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(4.5, 2.5, 7, 11) xRadius:1.5 yRadius:1.5]; p.lineWidth = 1.5; [p stroke];
                NSRectFill(NSMakeRect(7, 4.5, 2, 1.2)); break;
            case IconCaptions:
                p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1.25, 2.75, 13.5, 10.5) xRadius:2 yRadius:2]; p.lineWidth = 1.5; [p stroke];
                for (int i = 0; i < 2; i++) {
                    p = Stroke(1.4);
                    [p appendBezierPathWithArcWithCenter:NSMakePoint(5.8 + 4.8 * i, 8) radius:1.8 startAngle:55 endAngle:305]; [p stroke];
                }
                break;
            case IconPerson:
                [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(5, 8, 6, 6.5)] fill];
                p = [NSBezierPath bezierPath];
                [p appendBezierPathWithArcWithCenter:NSMakePoint(8, 1.5) radius:5.5 startAngle:0 endAngle:180]; [p closePath]; [p fill]; break;
            case IconLink: {
                NSAffineTransform *t = [NSAffineTransform transform];
                [t translateXBy:8 yBy:8]; [t rotateByDegrees:45]; [t concat];
                for (int s = -1; s <= 1; s += 2) {
                    p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(s < 0 ? -8 : 0.5, -2.5, 7.5, 5) xRadius:2.5 yRadius:2.5];
                    p.lineWidth = 1.5; [p stroke];
                }
                p = Stroke(1.5); [p moveToPoint:NSMakePoint(-3, 0)]; [p lineToPoint:NSMakePoint(3, 0)]; [p stroke]; break;
            }
            case IconClock:
                p = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1.75, 1.75, 12.5, 12.5)]; p.lineWidth = 1.5; [p stroke];
                p = Stroke(1.5); [p moveToPoint:NSMakePoint(8, 11.5)]; [p lineToPoint:NSMakePoint(8, 8)]; [p lineToPoint:NSMakePoint(10.5, 6.5)]; [p stroke]; break;
            case IconSearch:
                p = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(1.5, 5, 9.5, 9.5)]; p.lineWidth = 1.7; [p stroke];
                p = Stroke(2.2); [p moveToPoint:NSMakePoint(9.8, 6.2)]; [p lineToPoint:NSMakePoint(14, 2)]; [p stroke]; break;
            case IconVolume:
                p = [NSBezierPath bezierPath];
                [p moveToPoint:NSMakePoint(1, 5.5)]; [p lineToPoint:NSMakePoint(4, 5.5)]; [p lineToPoint:NSMakePoint(8, 2)];
                [p lineToPoint:NSMakePoint(8, 14)]; [p lineToPoint:NSMakePoint(4, 10.5)]; [p lineToPoint:NSMakePoint(1, 10.5)];
                [p closePath]; [p fill];
                for (int i = 0; i < 2; i++) {
                    p = Stroke(1.4);
                    [p appendBezierPathWithArcWithCenter:NSMakePoint(8, 8) radius:3 + 3 * i startAngle:-45 endAngle:45]; [p stroke];
                }
                break;
        }
        return YES;
    }];
    img.template = YES;
    return img;
}

NSImage *IconTinted(NSImage *icon) {
    return [NSImage imageWithSize:icon.size flipped:NO drawingHandler:^BOOL(NSRect r) {
        [icon drawInRect:r];
        [OnColor() set];
        NSRectFillUsingOperation(r, NSCompositeSourceAtop);
        return YES;
    }];
}

NSColor *OnColor(void) { return [NSColor colorWithSRGBRed:0.05 green:0.45 blue:0.95 alpha:1]; }
