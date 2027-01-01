#import "Sidebar.h"
#import <ImageIO/ImageIO.h>

@interface ThumbTable : NSTableView
@end
@implementation ThumbTable
- (BOOL)acceptsFirstResponder { return NO; } // espaço e setas continuam controlando o vídeo
@end

@interface ThumbCell : NSTableCellView
@property (nonatomic, copy) NSString *videoID;
@property (nonatomic, readonly) NSTextField *detail;
@end
@implementation ThumbCell
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) {
        NSImageView *iv = [[NSImageView alloc] initWithFrame:NSMakeRect(4, 5, 112, 63)];
        iv.imageScaling = NSImageScaleProportionallyUpOrDown;
        NSTextField *t = [self label:NSMakeRect(120, 20, f.size.width - 124, 49) size:11];
        ((NSTextFieldCell *)t.cell).wraps = YES;
        ((NSTextFieldCell *)t.cell).truncatesLastVisibleLine = YES;
        _detail = [self label:NSMakeRect(120, 4, f.size.width - 124, 15) size:10];
        _detail.lineBreakMode = NSLineBreakByTruncatingTail;
        _detail.textColor = NSColor.secondaryLabelColor;
        [self addSubview:iv];
        self.imageView = iv;
        self.textField = t;
    }
    return self;
}
- (NSTextField *)label:(NSRect)r size:(CGFloat)s {
    NSTextField *t = [[NSTextField alloc] initWithFrame:r];
    t.editable = NO; t.bordered = NO; t.drawsBackground = NO;
    t.font = [NSFont systemFontOfSize:s];
    t.autoresizingMask = NSViewWidthSizable;
    [self addSubview:t];
    return t;
}
@end

@interface Sidebar () <NSTableViewDataSource, NSTableViewDelegate>
@end

@implementation Sidebar {
    ThumbTable *_table;
    NSCache<NSString *, NSImage *> *_images;
}

- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) {
        _current = -1;
        _images = [NSCache new];
        _images.countLimit = 250;
        _table = [[ThumbTable alloc] initWithFrame:self.bounds];
        NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier:@"v"];
        c.width = f.size.width - 20;
        [_table addTableColumn:c];
        _table.headerView = nil;
        _table.rowHeight = 73;
        _table.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
        _table.allowsEmptySelection = YES;
        _table.dataSource = self;
        _table.delegate = self;
        _table.target = self;
        _table.action = @selector(clicked:);
        self.documentView = _table;
        self.hasVerticalScroller = YES;
    }
    return self;
}

- (void)setItems:(NSArray *)items {
    _items = [items copy];
    _current = -1;
    [_table reloadData];
    [_table scrollRowToVisible:0];
}

- (void)setCurrent:(NSInteger)i {
    if (i < 0 || i >= (NSInteger)_items.count) i = -1; // inclui NSNotFound
    _current = i;
    if (i < 0) { [_table deselectAll:nil]; return; }
    [_table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
    [_table scrollRowToVisible:i];
}

- (void)clicked:(id)s {
    NSInteger r = _table.clickedRow;
    if (r >= 0 && self.onPick) self.onPick(r);
    else self.current = _current;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)t { return _items.count; }

- (NSView *)tableView:(NSTableView *)t viewForTableColumn:(NSTableColumn *)c row:(NSInteger)row {
    ThumbCell *cell = [t makeViewWithIdentifier:@"cell" owner:nil];
    if (!cell) { cell = [[ThumbCell alloc] initWithFrame:NSMakeRect(0, 0, c.width, t.rowHeight)]; cell.identifier = @"cell"; }
    YTItem *i = _items[row];
    cell.videoID = i.videoID;
    cell.textField.stringValue = cell.toolTip = i.title;
    cell.detail.stringValue = i.length.length ? [NSString stringWithFormat:@"%@ · %@", i.length, i.channel] : i.channel;
    cell.imageView.image = [_images objectForKey:i.videoID];
    if (!cell.imageView.image) [self load:i.videoID into:cell];
    return cell;
}

// Só as linhas visíveis pedem miniatura; a decodificação reduzida ocorre fora da fila principal.
- (void)load:(NSString *)videoID into:(ThumbCell *)cell {
    __weak ThumbCell *weakCell = cell;
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/mqdefault.jpg", videoID]];
    [[NSURLSession.sharedSession dataTaskWithURL:u completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        CGImageSourceRef src = d ? CGImageSourceCreateWithData((__bridge CFDataRef)d, NULL) : NULL;
        if (!src) return;
        NSDictionary *o = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @224};
        CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)o);
        CFRelease(src);
        if (!cg) return;
        NSImage *img = [[NSImage alloc] initWithCGImage:cg size:NSMakeSize(112, 63)];
        CGImageRelease(cg);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_images setObject:img forKey:videoID];
            self->_thumbnailsShown++;
            if ([weakCell.videoID isEqualToString:videoID]) weakCell.imageView.image = img;
        });
    }] resume];
}
@end
