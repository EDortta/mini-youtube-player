#import "RemoteUI.h"
#import "L10n.h"
#import <QuartzCore/QuartzCore.h>

static const uint16_t kPort = 8765;
static const CGFloat kQR = 372;

@implementation RemoteUI {
    __weak NSWindow *_window;
    NSWindow *_sheet;
    NSImageView *_qr;
    NSTextField *_url;
    NSPopUpButton *_address;
    id<NSObject> _activity;
}

- (instancetype)initWithWindow:(NSWindow *)w {
    if ((self = [super init])) {
        _window = w;
        _server = [RemoteServer new];
        NSMutableDictionary *files = [NSMutableDictionary dictionary];
        NSDictionary *types = @{@"index.html": @"text/html; charset=utf-8", @"manifest.webmanifest": @"application/manifest+json",
                                @"icon-192.png": @"image/png", @"icon-512.png": @"image/png"};
        for (NSString *name in types) {
            NSData *d = [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:name ofType:nil inDirectory:@"remote"]];
            if (d) files[[name isEqualToString:@"index.html"] ? @"/" : [@"/" stringByAppendingString:name]] = @[types[name], d];
        }
        _server.files = files;
        __weak RemoteUI *me = self;
        _server.onClient = ^{ [me paired]; };
    }
    return self;
}

- (NSString *)token {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSString *t = [d stringForKey:@"remoteToken"];
    if (t.length != 32) { t = [RemoteServer newToken]; [d setObject:t forKey:@"remoteToken"]; }
    return t;
}
- (void)resume { if ([NSUserDefaults.standardUserDefaults boolForKey:@"remote"]) [self start]; }

- (BOOL)start {
    if (_server.running) return YES;
    if (!_server.files[@"/"] || ![_server startWithToken:self.token preferredPort:kPort]) { self.onStatus(L(@"Could not turn on the remote control")); return NO; }
    // Sem isto o sistema adormeceria o app em segundo plano e o celular ficaria sem resposta.
    _activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep reason:@"Remote control"];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"remote"];
    self.onChange(YES);
    return YES;
}
- (void)turnOff:(id)s {
    [_server stop];
    if (_activity) [NSProcessInfo.processInfo endActivity:_activity];
    _activity = nil;
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:@"remote"];
    [self close:nil];
    self.onChange(NO);
}
- (void)unpair:(id)s { // segredo novo: os celulares já pareados perdem o acesso
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"remoteToken"];
    [_server stop];
    if (![_server startWithToken:self.token preferredPort:kPort]) { [self turnOff:nil]; return; }
    [self refresh:nil];
}

// O segredo vai depois do #, que o navegador não envia pela rede ao abrir a página.
- (NSString *)link {
    NSString *ip = _address.titleOfSelectedItem ?: [RemoteServer addresses].firstObject ?: @"127.0.0.1";
    return [NSString stringWithFormat:@"http://%@:%d/#%@", ip, _server.port, self.token];
}

- (NSImage *)codeFor:(NSString *)text {
    CIFilter *f = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [f setValue:[text dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
    [f setValue:@"L" forKey:@"inputCorrectionLevel"];
    CIImage *ci = f.outputImage; // 1 pixel por módulo, com 1 módulo de margem
    if (!ci) return nil;
    NSBitmapImageRep *code = [[NSBitmapImageRep alloc] initWithCIImage:ci];
    // Desenha em pixels inteiros, com a margem branca de 4 módulos que as câmeras exigem para achar o código.
    const CGFloat side = kQR, n = code.pixelsWide - 2, px = floor(side / (n + 8)), from = floor((side - n * px) / 2);
    return [NSImage imageWithSize:NSMakeSize(side, side) flipped:NO drawingHandler:^BOOL(NSRect r) {
        [NSColor.whiteColor set];
        NSRectFill(r);
        [NSColor.blackColor set];
        for (NSInteger y = 0; y < n; y++) for (NSInteger x = 0; x < n; x++)
            if ([[code colorAtX:x + 1 y:y + 1] brightnessComponent] < 0.5) NSRectFill(NSMakeRect(from + x * px, from + (n - 1 - y) * px, px, px));
        return YES;
    }];
}
- (void)refresh:(id)s {
    _qr.image = [self codeFor:self.link];
    _url.stringValue = [self.link componentsSeparatedByString:@"#"].firstObject;
}

- (NSTextField *)label:(NSString *)s size:(CGFloat)size frame:(NSRect)r {
    NSTextField *t = [[NSTextField alloc] initWithFrame:r];
    t.editable = NO; t.bordered = NO; t.drawsBackground = NO;
    t.alignment = NSCenterTextAlignment; t.font = [NSFont systemFontOfSize:size]; t.stringValue = s;
    [_sheet.contentView addSubview:t];
    return t;
}
- (void)show:(id)s {
    if (_sheet || ![self start]) return;
    NSArray *ips = [RemoteServer addresses];
    if (!ips.count) { self.onStatus(L(@"No local network")); return; }
    _sheet = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 516) styleMask:NSTitledWindowMask backing:NSBackingStoreBuffered defer:NO];
    _sheet.releasedWhenClosed = NO;
    [self label:L(@"Point your phone's camera at the code. The phone must be on the same network.") size:13 frame:NSMakeRect(20, 468, 440, 38)];
    _qr = [[NSImageView alloc] initWithFrame:NSMakeRect((480 - kQR) / 2, 92, kQR, kQR)];
    _qr.imageScaling = NSImageScaleNone;
    [_sheet.contentView addSubview:_qr];
    _address = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(300, 60, 160, 26) pullsDown:NO];
    [_address addItemsWithTitles:ips];
    _address.target = self; _address.action = @selector(refresh:);
    _address.toolTip = L(@"If the phone cannot open the page, try the other network");
    _address.hidden = ips.count < 2;
    [_sheet.contentView addSubview:_address];
    _url = [self label:@"" size:11 frame:ips.count < 2 ? NSMakeRect(20, 62, 440, 18) : NSMakeRect(20, 62, 275, 18)];
    _url.textColor = NSColor.secondaryLabelColor;
    NSArray *titles = @[L(@"Turn off"), L(@"Disconnect phones"), L(@"Close")];
    SEL actions[] = {@selector(turnOff:), @selector(unpair:), @selector(close:)};
    const CGFloat xs[] = {12, 142, 338}, ws[] = {130, 196, 130};
    for (int i = 0; i < 3; i++) {
        NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(xs[i], 14, ws[i], 32)];
        b.title = titles[i]; b.bezelStyle = NSRoundedBezelStyle; b.target = self; b.action = actions[i];
        if (i == 2) b.keyEquivalent = @"\r";
        [_sheet.contentView addSubview:b];
    }
    [self refresh:nil];
    [_window beginSheet:_sheet completionHandler:nil];
}
- (void)close:(id)s {
    if (!_sheet) return;
    [_window endSheet:_sheet];
    [_sheet orderOut:nil];
    _sheet = nil; _qr = nil; _url = nil; _address = nil;
}
- (void)paired {
    if (!_sheet) return;
    [self close:nil];
    self.onStatus(L(@"Phone connected"));
}
#ifdef TESTING
- (NSWindow *)sheet { return _sheet; }
#endif
@end
