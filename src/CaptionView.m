#import "CaptionView.h"

@implementation CaptionView {
    CGFloat _font;
}
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) { self.wantsLayer = YES; self.hidden = YES; }
    return self;
}
- (NSView *)hitTest:(NSPoint)p { return nil; }

- (NSAttributedString *)string:(BOOL)outline {
    NSArray *colors = @[NSColor.whiteColor, [NSColor colorWithSRGBRed:1 green:0.9 blue:0.2 alpha:1],
                        [NSColor colorWithSRGBRed:0.4 green:1 blue:0.45 alpha:1], [NSColor colorWithSRGBRed:0.4 green:0.95 blue:1 alpha:1]];
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.alignment = NSCenterTextAlignment;
    NSMutableDictionary *a = [@{NSFontAttributeName: [NSFont systemFontOfSize:_font weight:NSFontWeightMedium], NSParagraphStyleAttributeName: p,
                                NSForegroundColorAttributeName: colors[(NSUInteger)_style[@"color"].integerValue % colors.count]} mutableCopy];
    if (outline) { a[NSStrokeWidthAttributeName] = @18; a[NSStrokeColorAttributeName] = NSColor.blackColor; }
    return [[NSAttributedString alloc] initWithString:_text ?: @"" attributes:a];
}

- (void)layoutInRect:(NSRect)r insetBottom:(CGFloat)bottom top:(CGFloat)top {
    self.hidden = !_text.length || r.size.height < 40;
    if (self.hidden) return;
    const CGFloat scale[] = {0.042, 0.056, 0.075, 0.1};
    _font = MAX(11, round(r.size.height * scale[(NSUInteger)_style[@"size"].integerValue % 4]));
    NSSize pad = NSMakeSize(round(_font * 0.5), round(_font * 0.2));
    NSRect t = [[self string:NO] boundingRectWithSize:NSMakeSize(r.size.width * 0.9 - 2 * pad.width, r.size.height) options:NSStringDrawingUsesLineFragmentOrigin];
    CGFloat w = ceil(t.size.width) + 2 * pad.width + 2, h = MIN(ceil(t.size.height) + 2 * pad.height, r.size.height), gap = round(r.size.height * 0.04);
    CGFloat y = _style[@"top"].integerValue ? NSMaxY(r) - top - gap - h : NSMinY(r) + bottom + gap;
    NSRect f = NSMakeRect(round(NSMidX(r) - w / 2), round(y), w, h);
    if (!NSEqualRects(f, self.frame)) self.frame = f;
}

- (void)setText:(NSString *)t { _text = [t copy]; self.needsDisplay = YES; }
- (void)setStyle:(NSDictionary *)s { _style = [s copy]; self.needsDisplay = YES; }

- (void)drawRect:(NSRect)dirty {
    NSInteger back = _style[@"back"].integerValue;
    if (back) {
        [[NSColor colorWithWhite:0 alpha:back == 1 ? 0.6 : 1] set];
        [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:_font * 0.2 yRadius:_font * 0.2] fill];
    }
    NSRect in = NSInsetRect(self.bounds, round(_font * 0.5), round(_font * 0.2));
    if (!back) [[self string:YES] drawWithRect:in options:NSStringDrawingUsesLineFragmentOrigin];
    [[self string:NO] drawWithRect:in options:NSStringDrawingUsesLineFragmentOrigin];
}
@end
